#include <iostream>
#include <vector>
#include <cuda_runtime.h>

#include "utils/CudaCheck.cuh"

#include "renderer/Camera/Camera.cuh"
#include "renderer/Camera/GPUCameraManager.cuh"

#include "renderer/GPUScene/GPUSceneManager.cuh"

#include "renderer/RayTracingKernel.cuh"
#include "renderer/Hit/HittableList.cuh"
#include "renderer/Object/Sphere.cuh"
#include "renderer/Object/Triangle.cuh"
#include <windows.h>
#include "renderer/Image/ImageBuffer.cuh"

constexpr char ASCII_GRADIENT[] =
    " .`-':=+*ox%#@";

constexpr int ASCII_GRADIENT_SIZE =
    sizeof(ASCII_GRADIENT) - 1;

#define IMAGE_WIDTH     240
#define IMAGE_HEIGHT    135

float rgbToBrightness(const Pixel& color) {
    return (0.299f * color.r
         + 0.587f * color.g
         + 0.114f * color.b)/ 255.0f;
}

char brightnessToASCII(float brightness) {

    brightness = fminf(fmaxf(brightness, 0.0f), 1.0f);

    int index = static_cast<int>(
        brightness * (ASCII_GRADIENT_SIZE - 1)
    );

    return ASCII_GRADIENT[index];
}

char rgbToASCII(const Pixel& color) {

    float brightness = rgbToBrightness(color);

    return brightnessToASCII(brightness);
}

void setConsoleFont(int width, int height) {
    HANDLE hConsole = GetStdHandle(STD_OUTPUT_HANDLE);

    CONSOLE_FONT_INFOEX fontInfo{};
    fontInfo.cbSize = sizeof(CONSOLE_FONT_INFOEX);

    GetCurrentConsoleFontEx(hConsole, FALSE, &fontInfo);

    fontInfo.dwFontSize.X = width;
    fontInfo.dwFontSize.Y = height;

    SetCurrentConsoleFontEx(hConsole, FALSE, &fontInfo);
}

int main() {

    // 初始化相机

    CameraData camera;

    // 按照当前 CameraData 的实际构造接口调整
    camera.position = Vector3(0.0f, 0.0f, 0.0f);
    camera.target = Vector3(0.0f, 0.0f, -5.0f);
    camera.worldUp = Vector3(0.0f, 1.0f, 0.0f);

    camera.vfov = 60.0f;
    camera.aspectRatio = 800.0f / 600.0f;
    camera.focalLength = 1.0f;

    if (!camera.buildCoordinateSystem()) {
        std::cerr << "Failed to build camera coordinate system!\n";
        return -1;
    }

    if (!camera.buildViewport()) {
        std::cerr << "Failed to build camera viewport!\n";
        return -1;
    }


    // 构建 CPU 场景

    HittableList world;

    // 示例：添加一个球体
    world.add(std::make_shared<Sphere>(
        Vector3(0.0f, 0.0f, -6.0f),
        2.0f
    ));


    // 创建 GPU 管理器

    GPUCameraManager cameraManager;
    GPUSceneManager sceneManager;


    // 上传相机数据

    cameraManager.upload(camera);

    // 上传场景数据

    sceneManager.update(world);

    // 设置图像分辨率

    ImageBuffer image(IMAGE_WIDTH, IMAGE_HEIGHT);

    // 分配 GPU 命中结果数组

    Pixel* devicePixels = nullptr;

    CHECK(cudaMalloc(
        reinterpret_cast<void**>(&devicePixels),
        image.size() * sizeof(Pixel)
    ));


    // 配置 Block 和 Grid

    dim3 block(16, 16);

    dim3 grid(
        (IMAGE_WIDTH + block.x - 1) / block.x,
        (IMAGE_HEIGHT + block.y - 1) / block.y
    );


    // 启动 GPU Kernel

    rayHitTestKernel<<<grid, block>>>(
        cameraManager.getDeviceCamera(),
        sceneManager.getDeviceScene(),
        devicePixels,
        IMAGE_WIDTH,
        IMAGE_HEIGHT
    );

    // 检查 Kernel 执行状态

    CHECK(cudaGetLastError());
    CHECK(cudaDeviceSynchronize());

    // 将结果复制回 CPU

    CHECK(cudaMemcpy(
        image.data(),
        devicePixels,
        image.size() * sizeof(Pixel),
        cudaMemcpyDeviceToHost
    ));

    if (image.savePPM("render.ppm")) {
        std::cout << "Image saved: render.ppm\n";
    } else {
        std::cerr << "Failed to save image!\n";
    }

    // 输出测试结果

    std::cout << "========== Ray Tracing Test ==========\n";

    std::cout << "Image Width : " << IMAGE_WIDTH << '\n';
    std::cout << "Image Height: " << IMAGE_HEIGHT << '\n';
    std::cout << "Pixel Count : " << image.size() << '\n';

    for (int y = 0; y < IMAGE_HEIGHT; y++) {

        for (int x = 0; x < IMAGE_WIDTH; x++) {

            std::cout << rgbToASCII(image.getPixel(x, y));
        }

        std::cout << '\n';
    }


    // 释放 GPU 显存

    CHECK(cudaFree(devicePixels));


    std::cout << "Ray tracing test completed.\n";

    std::cin >> std::ws;

    return 0;
}