//
// Created by 14427 on 2026/12/15.
//

#ifndef CUDA_ASCII_3D_RENDERER_AMBIENTOCCLUSION_CUH
#define CUDA_ASCII_3D_RENDERER_AMBIENTOCCLUSION_CUH

#include "math/Vector3.cuh"
#include "math/Ray.cuh"
#include "renderer/Image/Pixel.cuh"
#include "renderer/GPUScene/GPUScene.cuh"
#include "math/Matrix3x3.cuh"
#include "renderer/Light/AOSample.cuh"
#include "renderer/GPUScene/GPUSceneHit.cuh"

// 获取旋转后的世界坐标系 AO 方向
__device__
inline Vector3 getAODirection(
    const Matrix3x3& rotation,
    int index
) {
    // 从 GPU 常量内存读取局部采样方向
    float3 sample = deviceAODirections[index];

    // 转换为 Vector3
    Vector3 localDirection(
        sample.x,
        sample.y,
        sample.z
    );

    // 局部坐标系 -> 世界坐标系
    return rotation * localDirection;
}

//计算环境光可见度
__device__
inline float calculateAmbientVisibility(
    const GPUScene& scene,
    const Vector3&  position,
    const Vector3&  normal,
    float radius
    ) {

    constexpr float epsilon = 0.001f;

    if (radius <= epsilon) {
        return 1.0f;
    }

    //沿法线方向偏移，防止射线击中自己
    Vector3 origin = position + normal * epsilon;

    //遮挡计数器
    int blockedCount = 0;

    Matrix3x3 rotation(normal);

    for (int i = 0; i < AOSampler::SAMPLE_COUNT; ++i) {

        Vector3 direction =
            getAODirection(rotation, i);

        Ray aoRay(origin, direction);

        if (anyHitGPUScene(
            scene,
            aoRay,
            epsilon,
            radius
            )) {
            ++blockedCount;
        }
    }

    float occlusion =
    static_cast<float>(blockedCount)
    / AOSampler::SAMPLE_COUNT;

    return 1.0f -  occlusion;

}


#endif //CUDA_ASCII_3D_RENDERER_AMBIENTOCCLUSION_CUH
