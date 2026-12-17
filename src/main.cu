#include <iostream>
#include <vector>
#include <memory>
#include <cmath>
#include <chrono>
#include <cstdio>
#include <algorithm>
#include <conio.h>

#include <cuda_runtime.h>

#ifndef NOMINMAX
#define NOMINMAX
#endif

#include <windows.h>

#include "utils/CudaCheck.cuh"

#include "math/Vector3.cuh"
#include "math/Matrix3x3.cuh"
#include "math/Transform.cuh"

#include "renderer/Camera/Camera.cuh"
#include "renderer/Camera/GPUCameraManager.cuh"

#include "renderer/GPUScene/GPUScene.cuh"
#include "renderer/GPUScene/GPUSceneManager.cuh"

#include "renderer/Image/ImageBuffer.cuh"

#include "renderer/Light/AOSample.cuh"
#include "renderer/Light/AmbientOcclusion.cuh"

#include "renderer/RayTracingKernel.cuh"


// ============================================================
// 全局渲染参数
// ============================================================

constexpr int IMAGE_WIDTH  = 360;
constexpr int IMAGE_HEIGHT = 270;

constexpr float PI = 3.14159265358979323846f;

constexpr float INNER_RADIUS = 2.3f;
constexpr float OUTER_RADIUS = 3.6f;

// 初始旋转速度，单位：度/秒
constexpr float INITIAL_ROTATION_SPEED = 45.0f;

// 控制台字符高度与宽度之比
constexpr float CHARACTER_ASPECT = 2.0f;


// ============================================================
// ASCII 字符集
// ============================================================

constexpr char ASCII_GRADIENT[] =
    " .`-':=+*ox%#@";

constexpr int ASCII_GRADIENT_SIZE =
    sizeof(ASCII_GRADIENT) - 1;


// ============================================================
// RGB 转灰度亮度
// ============================================================

float rgbToBrightness(const Pixel& color) {

    return (
        0.299f * color.r +
        0.587f * color.g +
        0.114f * color.b
    ) / 255.0f;
}


// ============================================================
// 灰度亮度转 ASCII
// ============================================================

char brightnessToASCII(float brightness) {

    brightness = fminf(
        fmaxf(brightness, 0.0f),
        1.0f
    );

    int index = static_cast<int>(
        brightness * (ASCII_GRADIENT_SIZE - 1)
    );

    return ASCII_GRADIENT[index];
}


// ============================================================
// RGB 转 ASCII
// ============================================================

char rgbToASCII(const Pixel& color) {

    return brightnessToASCII(
        rgbToBrightness(color)
    );
}


// ============================================================
// 控制台光标管理
// ============================================================

class ConsoleCursor {

private:

    HANDLE console;

    CONSOLE_CURSOR_INFO originalInfo{};

    bool valid = false;

public:

    ConsoleCursor() {

        console = GetStdHandle(STD_OUTPUT_HANDLE);

        if (GetConsoleCursorInfo(
            console,
            &originalInfo
        )) {

            valid = true;

            CONSOLE_CURSOR_INFO hidden = originalInfo;

            hidden.bVisible = FALSE;

            SetConsoleCursorInfo(console, &hidden);
        }
    }

    ~ConsoleCursor() {

        if (valid) {

            SetConsoleCursorInfo(
                console,
                &originalInfo
            );
        }
    }

    ConsoleCursor(const ConsoleCursor&) = delete;

    ConsoleCursor& operator=(
        const ConsoleCursor&
    ) = delete;
};


// ============================================================
// 初始化相机
// ============================================================

bool initializeCamera(CameraData& camera) {

    camera.position = Vector3(
        -1.55f,
        3.10f,
        2.00f
    );

    camera.target = Vector3(
        0.0f,
        -0.25f,
        -8.0f
    );

    camera.worldUp = Vector3(
        0.0f,
        1.0f,
        0.0f
    );

    camera.vfov = 47.0f;

    camera.aspectRatio =
        static_cast<float>(IMAGE_WIDTH)
        / IMAGE_HEIGHT;

    camera.focalLength = 1.0f;

    if (!camera.buildCoordinateSystem()) {

        std::cerr
            << "Failed to build camera coordinate system!\n";

        return false;
    }

    if (!camera.buildViewport()) {

        std::cerr
            << "Failed to build camera viewport!\n";

        return false;
    }

    return true;
}


// ============================================================
// 构建星形二十面体局部模型
// ============================================================

std::vector<TriangleData> createStarMesh() {

    std::vector<TriangleData> triangles;

    triangles.reserve(60);

    // 黄金比例
    const float p =
        (1.0f + sqrtf(5.0f)) * 0.5f;


    // 正二十面体12个基础顶点
    Vector3 vertices[12] = {

        Vector3(-1,  p,  0),
        Vector3( 1,  p,  0),
        Vector3(-1, -p,  0),
        Vector3( 1, -p,  0),

        Vector3( 0, -1,  p),
        Vector3( 0,  1,  p),
        Vector3( 0, -1, -p),
        Vector3( 0,  1, -p),

        Vector3( p,  0, -1),
        Vector3( p,  0,  1),
        Vector3(-p,  0, -1),
        Vector3(-p,  0,  1)
    };


    // 基础模型缩放
    for (Vector3& vertex : vertices) {

        vertex =
            vertex.normalized() * INNER_RADIUS;
    }


    // 正二十面体三角形索引
    constexpr int faces[20][3] = {

        {0, 11, 5},
        {0, 5, 1},
        {0, 1, 7},
        {0, 7, 10},
        {0, 10, 11},

        {1, 5, 9},
        {5, 11, 4},
        {11, 10, 2},
        {10, 7, 6},
        {7, 1, 8},

        {3, 9, 4},
        {3, 4, 2},
        {3, 2, 6},
        {3, 6, 8},
        {3, 8, 9},

        {4, 9, 5},
        {2, 4, 11},
        {6, 2, 10},
        {8, 6, 7},
        {9, 8, 1}
    };


    // 每个三角形向外延伸一个三棱锥
    for (const auto& face : faces) {

        const Vector3& A = vertices[face[0]];
        const Vector3& B = vertices[face[1]];
        const Vector3& C = vertices[face[2]];

        // 三角形中心
        Vector3 center =
            (A + B + C) * (1.0f / 3.0f);

        // 三棱锥尖顶
        Vector3 tip =
            center.normalized() * OUTER_RADIUS;

        // 添加三个侧面
        triangles.emplace_back(A, B, tip);

        triangles.emplace_back(B, C, tip);

        triangles.emplace_back(C, A, tip);
    }

    return triangles;
}


// ============================================================
// 更新模型世界坐标
// ============================================================

void updateMeshTransform(
    const std::vector<TriangleData>& localMesh,
    std::vector<TriangleData>& worldMesh,
    const Transform& transform
) {

    for (size_t i = 0; i < localMesh.size(); ++i) {

        const TriangleData& src = localMesh[i];

        TriangleData& dst = worldMesh[i];

        dst.v0 = transform.transformPoint(src.v0);

        dst.v1 = transform.transformPoint(src.v1);

        dst.v2 = transform.transformPoint(src.v2);
    }
}


// ============================================================
// 帧率统计
// ============================================================

struct FrameStatistics {

    using Clock = std::chrono::steady_clock;

    Clock::time_point startTime = Clock::now();

    unsigned long long totalFrames = 0;

    int intervalFrames = 0;

    float fps = 0.0f;

    float frameTimeMs = 0.0f;

    float gpuTimeMs = 0.0f;


    void update(float currentGPUTime) {

        ++totalFrames;
        ++intervalFrames;

        gpuTimeMs = currentGPUTime;

        auto currentTime = Clock::now();

        float elapsed =
            std::chrono::duration<float>(
                currentTime - startTime
            ).count();

        // 每0.5秒更新一次平均帧率
        if (elapsed >= 0.5f) {

            fps =
                static_cast<float>(intervalFrames)
                / elapsed;

            frameTimeMs = 1000.0f / fps;

            intervalFrames = 0;

            startTime = currentTime;
        }
    }
};


// ============================================================
// 控制台实时 ASCII 渲染器
// ============================================================

class ASCIIConsole {

private:

    HANDLE console;

    std::vector<CHAR_INFO> buffer;

    int width = 0;
    int height = 0;


    // 在字符缓冲区写入文本
    void drawText(
        int x,
        int y,
        const char* text,
        WORD color
    ) {

        if (y < 0 || y >= height) {
            return;
        }

        for (int i = 0; text[i] != '\0'; ++i) {

            int px = x + i;

            if (px >= width) {
                break;
            }

            if (px < 0) {
                continue;
            }

            int index = y * width + px;

            buffer[index].Char.AsciiChar = text[i];

            buffer[index].Attributes = color;
        }
    }


    // 更新控制台尺寸
    bool updateSize(
        CONSOLE_SCREEN_BUFFER_INFO& info
    ) {

        if (!GetConsoleScreenBufferInfo(
            console,
            &info
        )) {
            return false;
        }

        int newWidth =
            info.srWindow.Right
            - info.srWindow.Left + 1;

        int newHeight =
            info.srWindow.Bottom
            - info.srWindow.Top + 1;

        if (newWidth < 40 || newHeight < 12) {
            return false;
        }

        // 仅在窗口大小变化时调整缓冲区
        if (newWidth != width ||
            newHeight != height) {

            width = newWidth;
            height = newHeight;

            buffer.resize(
                static_cast<size_t>(width) * height
            );
        }

        return true;
    }


public:

    ASCIIConsole() {

        console = GetStdHandle(
            STD_OUTPUT_HANDLE
        );
    }


    // 输出完整一帧
    bool display(
        const ImageBuffer& image,
        const FrameStatistics& stats,
        float rotationSpeed,
        bool paused,
        size_t triangleCount
    ) {

        CONSOLE_SCREEN_BUFFER_INFO info{};

        if (!updateSize(info)) {
            return false;
        }


        // ----------------------------------------------------
        // 清空本帧字符缓冲区
        // ----------------------------------------------------

        CHAR_INFO emptyCell{};

        emptyCell.Char.AsciiChar = ' ';

        emptyCell.Attributes =
            FOREGROUND_RED |
            FOREGROUND_GREEN |
            FOREGROUND_BLUE;

        std::fill(
            buffer.begin(),
            buffer.end(),
            emptyCell
        );


        // ----------------------------------------------------
        // 颜色设置
        // ----------------------------------------------------

        constexpr WORD white =
            FOREGROUND_RED |
            FOREGROUND_GREEN |
            FOREGROUND_BLUE |
            FOREGROUND_INTENSITY;

        constexpr WORD green =
            FOREGROUND_GREEN |
            FOREGROUND_INTENSITY;

        constexpr WORD cyan =
            FOREGROUND_GREEN |
            FOREGROUND_BLUE |
            FOREGROUND_INTENSITY;

        constexpr WORD yellow =
            FOREGROUND_RED |
            FOREGROUND_GREEN |
            FOREGROUND_INTENSITY;


        // ----------------------------------------------------
        // 顶部性能统计
        // ----------------------------------------------------

        char line1[256];
        char line2[256];

        std::snprintf(
            line1,
            sizeof(line1),
            " CUDA ASCII 3D | FPS: %.1f | Frame: %.2f ms"
            " | GPU: %.2f ms | Total: %llu",
            stats.fps,
            stats.frameTimeMs,
            stats.gpuTimeMs,
            stats.totalFrames
        );

        std::snprintf(
            line2,
            sizeof(line2),
            " Triangles: %zu | AO: %d | Speed: %.1f deg/s"
            " | Resolution: %d x %d | %s",
            triangleCount,
            AOSampler::SAMPLE_COUNT,
            rotationSpeed,
            image.getWidth(),
            image.getHeight(),
            paused ? "PAUSED" : "RUNNING"
        );

        drawText(0, 0, line1, green);

        drawText(
            0,
            1,
            line2,
            paused ? yellow : cyan
        );


        // ----------------------------------------------------
        // 计算 ASCII 显示尺寸
        // ----------------------------------------------------

        constexpr int headerRows = 3;
        constexpr int footerRows = 2;

        int availableRows =
            height - headerRows - footerRows;

        float imageAspect =
            static_cast<float>(image.getWidth())
            / image.getHeight();

        int cols = width;

        int rows = static_cast<int>(
            cols / (imageAspect * CHARACTER_ASPECT)
        );

        // 高度不足时缩小显示区域
        if (rows > availableRows) {

            rows = availableRows;

            cols = static_cast<int>(
                rows * imageAspect * CHARACTER_ASPECT
            );
        }

        cols = std::max(1, cols);
        rows = std::max(1, rows);

        // 屏幕居中
        int offsetX = (width - cols) / 2;

        int offsetY =
            headerRows + (availableRows - rows) / 2;


        // ----------------------------------------------------
        // 图像采样与 ASCII 映射
        // ----------------------------------------------------

        for (int y = 0; y < rows; ++y) {

            for (int x = 0; x < cols; ++x) {

                int imageX = static_cast<int>(
                    (x + 0.5f)
                    * image.getWidth() / cols
                );

                int imageY = static_cast<int>(
                    (y + 0.5f)
                    * image.getHeight() / rows
                );

                imageX = std::min(
                    imageX,
                    image.getWidth() - 1
                );

                imageY = std::min(
                    imageY,
                    image.getHeight() - 1
                );

                const Pixel& pixel =
                    image.getPixel(imageX, imageY);

                char character = rgbToASCII(pixel);

                int index =
                    (y + offsetY) * width
                    + x + offsetX;

                buffer[index].Char.AsciiChar =
                    character;

                buffer[index].Attributes = white;
            }
        }


        // ----------------------------------------------------
        // 底部操作提示
        // ----------------------------------------------------

        drawText(
            0,
            height - 1,
            " [W] Faster   [S] Slower   [SPACE] Pause"
            "   [ESC] Exit",
            cyan
        );


        // ----------------------------------------------------
        // 一次性刷新整个字符缓冲区
        // ----------------------------------------------------

        COORD bufferSize{
            static_cast<SHORT>(width),
            static_cast<SHORT>(height)
        };

        COORD bufferOrigin{0, 0};

        SMALL_RECT region = info.srWindow;

        return WriteConsoleOutputA(
            console,
            buffer.data(),
            bufferSize,
            bufferOrigin,
            &region
        ) != 0;
    }
};


// ============================================================
// 主程序
// ============================================================

int main() {

    using Clock = std::chrono::steady_clock;


    // ========================================================
    // 1. 初始化控制台
    // ========================================================

    ConsoleCursor cursor;

    ASCIIConsole asciiConsole;


    // ========================================================
    // 2. 初始化 AO 采样器
    // ========================================================

    AOSampler aoSampler;

    uploadAOSamples(aoSampler);


    // ========================================================
    // 3. 初始化相机
    // ========================================================

    CameraData camera;

    if (!initializeCamera(camera)) {

        return -1;
    }


    // ========================================================
    // 4. 初始化原始模型
    // ========================================================

    const std::vector<TriangleData> localMesh =
        createStarMesh();

    std::vector<TriangleData> worldMesh(
        localMesh.size()
    );

    // 本场景中没有球体
    const std::vector<SphereData> spheres;


    // ========================================================
    // 5. 创建 GPU 管理器
    // ========================================================

    GPUCameraManager cameraManager;

    GPUSceneManager sceneManager;

    cameraManager.upload(camera);


    // ========================================================
    // 6. 初始化像素缓冲区
    // ========================================================

    ImageBuffer image(
        IMAGE_WIDTH,
        IMAGE_HEIGHT
    );

    const size_t imageBytes =
        image.size() * sizeof(Pixel);

    Pixel* devicePixels = nullptr;

    CHECK(cudaMalloc(
        reinterpret_cast<void**>(&devicePixels),
        imageBytes
    ));


    // ========================================================
    // 7. 配置 CUDA Grid 和 Block
    // ========================================================

    dim3 block(16, 16);

    dim3 grid(
        (IMAGE_WIDTH + block.x - 1) / block.x,
        (IMAGE_HEIGHT + block.y - 1) / block.y
    );


    // ========================================================
    // 8. 创建 GPU 计时器
    // ========================================================

    cudaEvent_t startEvent;
    cudaEvent_t stopEvent;

    CHECK(cudaEventCreate(&startEvent));

    CHECK(cudaEventCreate(&stopEvent));


    // ========================================================
    // 9. 初始化旋转参数
    // ========================================================

    const Vector3 rotationAxis(
        1.0f,
        2.0f,
        0.5f
    );

    float angle = 25.0f * PI / 180.0f;

    float rotationSpeed =
        INITIAL_ROTATION_SPEED;


    // ========================================================
    // 10. 初始化时间和状态变量
    // ========================================================

    FrameStatistics stats;

    auto lastTime = Clock::now();

    bool running = true;

    bool paused = false;

    bool displayOK = true;


    // ========================================================
    // 11. 实时渲染循环
    // ========================================================

    while (running) {

        // ----------------------------------------------------
        // 11.1 计算 DeltaTime
        // ----------------------------------------------------

        auto currentTime = Clock::now();

        float deltaTime =
            std::chrono::duration<float>(
                currentTime - lastTime
            ).count();

        lastTime = currentTime;


        // ----------------------------------------------------
        // 11.2 处理键盘输入
        // ----------------------------------------------------

        while (_kbhit()) {

            int key = _getch();

            // 跳过功能键的扩展键码
            if (key == 0 || key == 224) {

                _getch();

                continue;
            }

            switch (key) {

                // ESC 退出
                case 27:

                    running = false;

                    break;

                // 空格暂停
                case ' ':

                    paused = !paused;

                    break;

                // 增加旋转速度
                case 'w':
                case 'W':

                    rotationSpeed += 15.0f;

                    rotationSpeed = fminf(
                        rotationSpeed,
                        360.0f
                    );

                    break;

                // 降低旋转速度
                case 's':
                case 'S':

                    rotationSpeed -= 15.0f;

                    rotationSpeed = fmaxf(
                        rotationSpeed,
                        0.0f
                    );

                    break;
            }
        }

        if (!running) {
            break;
        }


        // ----------------------------------------------------
        // 11.3 更新时间相关的旋转角度
        // ----------------------------------------------------

        if (!paused) {

            float angularVelocity =
                rotationSpeed * PI / 180.0f;

            angle += angularVelocity * deltaTime;

            angle = fmodf(
                angle,
                2.0f * PI
            );
        }


        // ----------------------------------------------------
        // 11.4 构造旋转矩阵
        // ----------------------------------------------------

        Matrix3x3 rotation =
            Matrix3x3::rotationAxis(
                rotationAxis,
                angle
            );


        // ----------------------------------------------------
        // 11.5 构造模型空间变换
        // ----------------------------------------------------

        Transform modelTransform(
            rotation,
            camera.target
        );


        // ----------------------------------------------------
        // 11.6 更新三角形世界坐标
        // ----------------------------------------------------

        updateMeshTransform(
            localMesh,
            worldMesh,
            modelTransform
        );


        // ----------------------------------------------------
        // 11.7 上传最新 GPU 几何数据
        // ----------------------------------------------------

        sceneManager.sync(
            spheres,
            worldMesh
        );


        // ----------------------------------------------------
        // 11.8 启动 CUDA 光线追踪 Kernel
        // ----------------------------------------------------

        CHECK(cudaEventRecord(startEvent));

        rayHitTestKernel<<<grid, block>>>(
            cameraManager.getDeviceCamera(),
            sceneManager.getDeviceScene(),
            devicePixels,
            IMAGE_WIDTH,
            IMAGE_HEIGHT
        );

        CHECK(cudaGetLastError());

        CHECK(cudaEventRecord(stopEvent));

        CHECK(cudaDeviceSynchronize());


        // ----------------------------------------------------
        // 11.9 获取 GPU 执行时间
        // ----------------------------------------------------

        float gpuTimeMs = 0.0f;

        CHECK(cudaEventElapsedTime(
            &gpuTimeMs,
            startEvent,
            stopEvent
        ));


        // ----------------------------------------------------
        // 11.10 GPU 图像回传 CPU
        // ----------------------------------------------------

        CHECK(cudaMemcpy(
            image.data(),
            devicePixels,
            imageBytes,
            cudaMemcpyDeviceToHost
        ));


        // ----------------------------------------------------
        // 11.11 实时 ASCII 显示
        // ----------------------------------------------------

        stats.gpuTimeMs = gpuTimeMs;

        displayOK = asciiConsole.display(
            image,
            stats,
            rotationSpeed,
            paused,
            worldMesh.size()
        );

        if (!displayOK) {

            running = false;

            break;
        }


        // ----------------------------------------------------
        // 11.12 更新 FPS
        // ----------------------------------------------------

        stats.update(gpuTimeMs);


        // ----------------------------------------------------
        // 暂停时降低资源消耗
        // ----------------------------------------------------

        if (paused) {

            Sleep(30);
        }
    }


    // ========================================================
    // 12. 释放 GPU 资源
    // ========================================================

    CHECK(cudaEventDestroy(startEvent));

    CHECK(cudaEventDestroy(stopEvent));

    CHECK(cudaFree(devicePixels));

    devicePixels = nullptr;


    // ========================================================
    // 13. 保存最后一帧图像
    // ========================================================

    if (stats.totalFrames > 0) {

        if (!image.savePPM("render.ppm")) {

            std::cerr << "Failed to save render.ppm\n";
        }
    }


    // ========================================================
    // 14. 程序结束
    // ========================================================

    if (!displayOK) {

        std::cerr
            << "Console output failed.\n"
            << "Please run in Windows Terminal or PowerShell.\n"
            << "Minimum console size: 40 x 12.\n";

        return -1;
    }

    std::cout << "\nRendering stopped.\n";

    std::cout << "Total Frames: "
              << stats.totalFrames << '\n';

    return 0;
}