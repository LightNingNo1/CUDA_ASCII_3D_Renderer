#include <iostream>
#include <vector>
#include <memory>
#include <cmath>
#include <cuda_runtime.h>
#include <windows.h>

#include "utils/CudaCheck.cuh"

#include "renderer/Camera/Camera.cuh"
#include "renderer/Camera/GPUCameraManager.cuh"

#include "renderer/GPUScene/GPUSceneManager.cuh"

#include "renderer/Hit/HittableList.cuh"

#include "renderer/Object/Sphere.cuh"
#include "renderer/Object/Triangle.cuh"

#include "renderer/Image/ImageBuffer.cuh"

#include "renderer/Light/AOSample.cuh"
#include "renderer/Light/AmbientOcclusion.cuh"

#include "renderer/RayTracingKernel.cuh"


// ============================================================
// 渲染参数
// ============================================================

constexpr int IMAGE_WIDTH  = 240;
constexpr int IMAGE_HEIGHT = 180;

constexpr char ASCII_GRADIENT[] =
    " .`-':=+*ox%#@";

constexpr int ASCII_GRADIENT_SIZE =
    sizeof(ASCII_GRADIENT) - 1;


// ============================================================
// ASCII 灰度映射
// ============================================================

float rgbToBrightness(const Pixel& color) {

    return (
        0.299f * color.r +
        0.587f * color.g +
        0.114f * color.b
    ) / 255.0f;
}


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


char rgbToASCII(const Pixel& color) {

    float brightness = rgbToBrightness(color);

    return brightnessToASCII(brightness);
}


// ============================================================
// 控制台字体设置
// ============================================================

void setConsoleFont(int width, int height) {

    HANDLE hConsole = GetStdHandle(STD_OUTPUT_HANDLE);

    CONSOLE_FONT_INFOEX fontInfo{};
    fontInfo.cbSize = sizeof(CONSOLE_FONT_INFOEX);

    if (!GetCurrentConsoleFontEx(
        hConsole,
        FALSE,
        &fontInfo
    )) {
        return;
    }

    fontInfo.dwFontSize.X = static_cast<SHORT>(width);
    fontInfo.dwFontSize.Y = static_cast<SHORT>(height);

    SetCurrentConsoleFontEx(
        hConsole,
        FALSE,
        &fontInfo
    );
}


// ============================================================
// 添加矩形
// ============================================================

void addQuad(
    HittableList& world,
    const Vector3& a,
    const Vector3& b,
    const Vector3& c,
    const Vector3& d
) {

    world.add(std::make_shared<Triangle>(
        a, b, c
    ));

    world.add(std::make_shared<Triangle>(
        a, c, d
    ));
}


// ============================================================
// 添加轴对齐长方体
// ============================================================

void addBox(
    HittableList& world,
    const Vector3& minPoint,
    const Vector3& maxPoint
) {

    float x0 = minPoint.x;
    float y0 = minPoint.y;
    float z0 = minPoint.z;

    float x1 = maxPoint.x;
    float y1 = maxPoint.y;
    float z1 = maxPoint.z;

    // 前面四个顶点
    Vector3 A(x0, y0, z1);
    Vector3 B(x1, y0, z1);
    Vector3 C(x1, y1, z1);
    Vector3 D(x0, y1, z1);

    // 后面四个顶点
    Vector3 E(x0, y0, z0);
    Vector3 F(x1, y0, z0);
    Vector3 G(x1, y1, z0);
    Vector3 H(x0, y1, z0);

    // 前面 +Z
    addQuad(world, A, B, C, D);

    // 后面 -Z
    addQuad(world, F, E, H, G);

    // 左面 -X
    addQuad(world, E, A, D, H);

    // 右面 +X
    addQuad(world, B, F, G, C);

    // 顶面 +Y
    addQuad(world, D, C, G, H);

    // 底面 -Y
    addQuad(world, E, F, B, A);
}


// ============================================================
// 构建测试场景
// ============================================================

void buildDemoScene(HittableList& world) {

    world.clear();

    constexpr float groundY = -2.0f;


    // --------------------------------------------------------
    // 1. 地面
    // --------------------------------------------------------

    addQuad(
        world,
        Vector3(-10.0f, groundY, -2.0f),
        Vector3( 10.0f, groundY, -2.0f),
        Vector3( 10.0f, groundY, -16.0f),
        Vector3(-10.0f, groundY, -16.0f)
    );


    // --------------------------------------------------------
    // 2. 左侧石柱
    // --------------------------------------------------------

    addBox(
        world,
        Vector3(-4.00f, groundY, -10.0f),
        Vector3(-3.25f, 2.10f, -8.80f)
    );


    // --------------------------------------------------------
    // 3. 右侧石柱
    // --------------------------------------------------------

    addBox(
        world,
        Vector3(0.00f, groundY, -10.0f),
        Vector3(0.75f, 2.10f, -8.80f)
    );


    // --------------------------------------------------------
    // 4. 石门横梁
    // --------------------------------------------------------

    addBox(
        world,
        Vector3(-4.35f, 2.10f, -10.20f),
        Vector3( 1.10f, 2.85f, -8.60f)
    );


    // --------------------------------------------------------
    // 5. 右侧阶梯
    // --------------------------------------------------------

    constexpr int stepCount = 3;

    constexpr float stepWidth = 1.20f;
    constexpr float stepHeight = 0.82f;

    constexpr float startX = 1.25f;

    for (int i = 0; i < stepCount; ++i) {

        float x0 = startX + i * stepWidth;

        float x1 =
            startX + (i + 1) * stepWidth;

        float topY =
            groundY + (i + 1) * stepHeight;

        addBox(
            world,
            Vector3(x0, groundY, -9.60f),
            Vector3(x1, topY, -6.80f)
        );
    }


    // --------------------------------------------------------
    // 6. 石门前的大球体
    // --------------------------------------------------------

    constexpr float sphereRadius1 = 1.20f;

    world.add(std::make_shared<Sphere>(
        Vector3(
            -1.95f,
            groundY + sphereRadius1,
            -7.00f
        ),
        sphereRadius1
    ));


    // --------------------------------------------------------
    // 7. 前景小球体
    // --------------------------------------------------------

    constexpr float sphereRadius2 = 0.60f;

    world.add(std::make_shared<Sphere>(
        Vector3(
            -3.25f,
            groundY + sphereRadius2,
            -5.60f
        ),
        sphereRadius2
    ));


    // --------------------------------------------------------
    // 8. 第一层阶梯上的球体
    // --------------------------------------------------------

    constexpr float sphereRadius3 = 0.40f;

    world.add(std::make_shared<Sphere>(
        Vector3(
            startX + stepWidth * 0.5f,
            groundY + stepHeight + sphereRadius3,
            -7.60f
        ),
        sphereRadius3
    ));


    // --------------------------------------------------------
    // 9. 最高阶梯上的球体
    // --------------------------------------------------------

    constexpr float sphereRadius4 = 0.72f;

    world.add(std::make_shared<Sphere>(
        Vector3(
            startX + stepWidth * 2.5f,
            groundY + stepHeight * 3 + sphereRadius4,
            -8.20f
        ),
        sphereRadius4
    ));
}


// ============================================================
// 初始化相机
// ============================================================

bool initializeCamera(CameraData& camera) {

    // 相机位置
    camera.position = Vector3(
        -1.55f,
        3.10f,
        2.00f
    );

    // 观察目标
    camera.target = Vector3(
        0.0f,
        -0.25f,
        -8.0f
    );

    // 世界上方向
    camera.worldUp = Vector3(
        0.0f,
        1.0f,
        0.0f
    );

    // 垂直视场角
    camera.vfov = 47.0f;

    // 图像宽高比
    camera.aspectRatio =
        static_cast<float>(IMAGE_WIDTH)
        / IMAGE_HEIGHT;

    camera.focalLength = 1.0f;

    // 构建相机坐标系
    if (!camera.buildCoordinateSystem()) {

        std::cerr
            << "Failed to build camera coordinate system!\n";

        return false;
    }

    // 构建视口
    if (!camera.buildViewport()) {

        std::cerr
            << "Failed to build camera viewport!\n";

        return false;
    }

    return true;
}


// ============================================================
// ASCII 输出
// ============================================================

void printASCII(const ImageBuffer& image) {

    for (int y = 0; y < image.getHeight(); ++y) {

        for (int x = 0; x < image.getWidth(); ++x) {

            std::cout << rgbToASCII(
                image.getPixel(x, y)
            );
        }

        std::cout << '\n';
    }
}


// ============================================================
// 主程序
// ============================================================

int main() {

    // 可选：设置控制台字体
    // setConsoleFont(6, 6);


    // --------------------------------------------------------
    // 1. 初始化 AO 采样器
    // --------------------------------------------------------

    AOSampler aoSampler;

    uploadAOSamples(aoSampler);


    // --------------------------------------------------------
    // 2. 初始化相机
    // --------------------------------------------------------

    CameraData camera;

    if (!initializeCamera(camera)) {
        return -1;
    }


    // --------------------------------------------------------
    // 3. 构建 CPU 场景
    // --------------------------------------------------------

    HittableList world;

    buildDemoScene(world);


    // --------------------------------------------------------
    // 4. 创建 GPU 管理器
    // --------------------------------------------------------

    GPUCameraManager cameraManager;
    GPUSceneManager sceneManager;


    // --------------------------------------------------------
    // 5. 上传相机和场景数据
    // --------------------------------------------------------

    cameraManager.upload(camera);

    sceneManager.update(world);


    // --------------------------------------------------------
    // 6. 创建图像缓冲区
    // --------------------------------------------------------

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


    // --------------------------------------------------------
    // 7. 配置 CUDA Grid 和 Block
    // --------------------------------------------------------

    dim3 block(16, 16);

    dim3 grid(
        (IMAGE_WIDTH + block.x - 1) / block.x,
        (IMAGE_HEIGHT + block.y - 1) / block.y
    );


    // --------------------------------------------------------
    // 8. 创建 GPU 计时器
    // --------------------------------------------------------

    cudaEvent_t startEvent;
    cudaEvent_t stopEvent;

    CHECK(cudaEventCreate(&startEvent));
    CHECK(cudaEventCreate(&stopEvent));

    CHECK(cudaEventRecord(startEvent));


    // --------------------------------------------------------
    // 9. 启动光线追踪 Kernel
    // --------------------------------------------------------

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


    // --------------------------------------------------------
    // 10. 计算 GPU Kernel 执行时间
    // --------------------------------------------------------

    float renderTimeMs = 0.0f;

    CHECK(cudaEventElapsedTime(
        &renderTimeMs,
        startEvent,
        stopEvent
    ));

    CHECK(cudaEventDestroy(startEvent));
    CHECK(cudaEventDestroy(stopEvent));


    // --------------------------------------------------------
    // 11. GPU 图像回传 CPU
    // --------------------------------------------------------

    CHECK(cudaMemcpy(
        image.data(),
        devicePixels,
        imageBytes,
        cudaMemcpyDeviceToHost
    ));


    // --------------------------------------------------------
    // 12. 释放 GPU 像素缓冲区
    // --------------------------------------------------------

    CHECK(cudaFree(devicePixels));

    devicePixels = nullptr;


    // --------------------------------------------------------
    // 13. 保存 PPM 图像
    // --------------------------------------------------------

    bool saved = image.savePPM("render.ppm");

    if (!saved) {
        std::cerr << "Failed to save render.ppm!\n";
    }


    // --------------------------------------------------------
    // 14. 输出场景统计信息
    // --------------------------------------------------------

    GPUScene sceneInfo = sceneManager.getScene();

    std::cout << "\n";
    std::cout << "========================================\n";
    std::cout << "        CUDA ASCII 3D Renderer          \n";
    std::cout << "========================================\n";

    std::cout << "Image Width      : "
              << IMAGE_WIDTH << '\n';

    std::cout << "Image Height     : "
              << IMAGE_HEIGHT << '\n';

    std::cout << "Pixel Count      : "
              << image.size() << '\n';

    std::cout << "Scene Objects    : "
              << world.objects.size() << '\n';

    std::cout << "Sphere Count     : "
              << sceneInfo.sphereCount << '\n';

    std::cout << "Triangle Count   : "
              << sceneInfo.triangleCount << '\n';

    std::cout << "AO Sample Count  : "
              << AOSampler::SAMPLE_COUNT << '\n';

    std::cout << "Block Size       : "
              << block.x << " x " << block.y << '\n';

    std::cout << "Grid Size        : "
              << grid.x << " x " << grid.y << '\n';

    std::cout << "GPU Kernel Time  : "
              << renderTimeMs << " ms\n";

    if (saved) {
        std::cout << "Image Saved      : render.ppm\n";
    }

    std::cout << "========================================\n\n";


    // --------------------------------------------------------
    // 15. 输出 ASCII 图像
    // --------------------------------------------------------

    printASCII(image);


    // --------------------------------------------------------
    // 16. 程序结束
    // --------------------------------------------------------

    std::cout << "\nRendering completed.\n";

    std::cin >> std::ws;

    return saved ? 0 : -1;
}