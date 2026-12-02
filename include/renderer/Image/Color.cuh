//
// Created by 14427 on 2026/12/1.
//

#ifndef CUDA_ASCII_3D_RENDERER_COLOR_CUH
#define CUDA_ASCII_3D_RENDERER_COLOR_CUH

#include "renderer/Image/Pixel.cuh"
#include "math/Vector3.cuh"
#include "Light/PointLight.cuh"

struct Color {
    float r;
    float g;
    float b;

    __host__ __device__
    Color() : r(0.0f), g(0.0f), b(0.0f) {}

    __host__ __device__
    Color(float r, float g, float b) : r(r), g(g), b(b) {}

    __host__ __device__
    Pixel toPixel() {
        float red = fminf(fmaxf(r, 0.0f), 1.0f);
        float green = fminf(fmaxf(g, 0.0f), 1.0f);
        float blue = fminf(fmaxf(b, 0.0f), 1.0f);

        return Pixel(
            static_cast<uint8_t>(red * 255.0f),
            static_cast<uint8_t>(green * 255.0f),
            static_cast<uint8_t>(blue * 255.0f)
        );
    }

    // Lambert 漫反射颜色计算
    __host__ __device__
    Color calculateDiffuseColor(
        const Vector3& point,
        const Vector3& normal,
        const PointLight& light
    ) const {

        // 从交点指向光源
        Vector3 lightVector = light.position - point;

        // 光源距离
        float distanceSquared = lightVector.dot(lightVector);

        if (distanceSquared <= 1e-8f) {
            return Color(
                r * light.ambient,
                g * light.ambient,
                b * light.ambient
            );
        }

        // 单位光照方向
        Vector3 lightDirection = lightVector.normalized();

        // Lambert 漫反射
        float diffuse = fmaxf(
            0.0f,
            normal.dot(lightDirection)
        );

        // 当前阶段先不考虑距离衰减
        float intensity =
            light.ambient + light.intensity * diffuse;

        // 限制亮度范围
        intensity = fminf(intensity, 1.0f);

        return Color(
            r * intensity,
            g * intensity,
            b * intensity
        );
    }



};


#endif //CUDA_ASCII_3D_RENDERER_COLOR_CUH
