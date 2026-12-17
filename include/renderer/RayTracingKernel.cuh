//
// Created by 14427 on 2026/11/28.
//

#ifndef CUDA_ASCII_3D_RENDERER_RAYTRACINGKERNEL_CUH
#define CUDA_ASCII_3D_RENDERER_RAYTRACINGKERNEL_CUH


#include <cfloat>

#include "Camera/Camera.cuh"
#include "math/Ray.cuh"
#include "GPUScene/GPUScene.cuh"
#include "GPUScene/GPUSceneHit.cuh"
#include "Hit/HitRecord.cuh"
#include "Image/Color.cuh"
#include "Image/Pixel.cuh"
#include "renderer/Light/Shadow.cuh"
#include "Image/ImageBuffer.cuh"
#include "renderer/Light/PointLight.cuh"
#include "renderer/Light/AmbientOcclusion.cuh"

// 每个线程负责一个像素的射线求交
__global__
void rayHitTestKernel(
    const CameraData* camera,
    const GPUScene* scene,
    Pixel* pixels,
    int imageWidth,
    int imageHeight
) {
    // 获取当前线程对应的像素坐标
    int x = blockIdx.x * blockDim.x + threadIdx.x;
    int y = blockIdx.y * blockDim.y + threadIdx.y;

    // 越界检查
    if (x >= imageWidth || y >= imageHeight) {
        return;
    }

    // 二维像素坐标转换为一维索引
    int index = y * imageWidth + x;

    Ray ray(Vector3(0,0,0), Vector3(0,0,1));

    // 生成当前像素对应的射线
    camera->getRayFromPixel(x, y,
        imageWidth,
        imageHeight,
        ray
    );

    // 当前线程独立的求交记录
    HitRecord record;

    // 执行场景求交
    bool hit = hitGPUScene(
        *scene,
        ray,
        0.001f,
        FLT_MAX,
        record
    );

    if (hit) {
        // AO 检测半径
        constexpr float aoRadius = 1.5f;

        // 计算环境光可见度
        float ambientVisibility =
            calculateAmbientVisibility(
                *scene,
                record.point,
                record.normal,
                aoRadius
            );

        //AO 灰度可视化
        constexpr bool debugAO = false;

        if (debugAO) {

            Color aoColor(
                ambientVisibility,
                ambientVisibility,
                ambientVisibility
            );

            pixels[index] = aoColor.toPixel();

            return;
        }

        PointLight light( Vector3(4.0f, 7.0f, -1.0f), 0.85f, 0.15f);

        // 环境光遮蔽
        light.ambient *= ambientVisibility;

        bool inShadow = isInShadow(*scene, record.point, record.normal, light);

        // lightDirection (-1.0f, 1.0f, 1.0f);
        //lightDirection = lightDirection.normalized();

        Color albedo(1.0f, 1.0f, 1.0f);

        Color color;
        if (inShadow) {

            // 阴影区域只保留环境光
            color = Color(
                albedo.r * light.ambient,
                albedo.g * light.ambient,
                albedo.b * light.ambient
            );

        } else {

            // 非阴影区域计算正常漫反射
            color = albedo.calculateDiffuseColor(
                record.point,
                record.normal,
                light
            );
        }



        pixels[index] = color.toPixel();
    }else {
        pixels[index] = Pixel(0,0,0);
    }

}



#endif //CUDA_ASCII_3D_RENDERER_RAYTRACINGKERNEL_CUH
