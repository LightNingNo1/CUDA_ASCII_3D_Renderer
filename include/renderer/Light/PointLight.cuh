//
// Created by 14427 on 2026/12/2.
//

#ifndef CUDA_ASCII_3D_RENDERER_POINTLIGHT_CUH
#define CUDA_ASCII_3D_RENDERER_POINTLIGHT_CUH

#include "math/Vector3.cuh"

struct PointLight {
    Vector3 position;

    float intensity;
    float ambient;

    __host__ __device__
    PointLight()
        : position(0.0f, 5.0f, 0.0f),
          intensity(0.85f),
          ambient(0.15f) {}

    __host__ __device__
    PointLight(
        const Vector3& position,
        float intensity,
        float ambient
    )
        : position(position),
          intensity(intensity),
          ambient(ambient) {}
};


#endif //CUDA_ASCII_3D_RENDERER_POINTLIGHT_CUH
