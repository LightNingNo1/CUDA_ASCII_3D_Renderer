//
// Created by 14427 on 2026/12/2.
//

#ifndef CUDA_ASCII_3D_RENDERER_SHADOW_CUH
#define CUDA_ASCII_3D_RENDERER_SHADOW_CUH


#include <cfloat>

#include "math/Vector3.cuh"
#include "math/Ray.cuh"
#include "renderer/Light/PointLight.cuh"
#include "renderer/GPUScene/GPUScene.cuh"
#include "renderer/GPUScene/GPUSceneHit.cuh"
#include "renderer/Hit/HitRecord.cuh"

// 判断交点是否处于阴影中
__device__
inline bool isInShadow(
    const GPUScene& scene,
    const Vector3& point,
    const Vector3& normal,
    const PointLight& light
) {
    constexpr float epsilon = 0.001f;

    // 计算从交点指向光源的向量
    Vector3 toLight = light.position - point;

    float distanceSquared = toLight.dot(toLight);

    if (distanceSquared <= epsilon * epsilon) {
        return false;
    }

    // 计算光源距离
    float lightDistance = sqrtf(distanceSquared);

    // 单位光照方向
    Vector3 lightDirection = toLight * (1.0f / lightDistance);

    // 如果光源位于表面背面，不需要检测阴影
    if (normal.dot(lightDirection) <= 0.0f) {
        return false;
    }

    // 阴影射线起点沿法线方向偏移
    Vector3 shadowOrigin = point + normal * epsilon;

    // 创建阴影射线
    Ray shadowRay(shadowOrigin, lightDirection);


    // 只检测交点与光源之间的物体
    bool blocked = anyHitGPUScene(
        scene,
        shadowRay,
        epsilon,
        lightDistance - epsilon
    );

    return blocked;
}


#endif //CUDA_ASCII_3D_RENDERER_SHADOW_CUH
