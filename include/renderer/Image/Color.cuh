//
// Created by 14427 on 2026/12/1.
//

#ifndef CUDA_ASCII_3D_RENDERER_COLOR_CUH
#define CUDA_ASCII_3D_RENDERER_COLOR_CUH

#include "renderer/Image/Pixel.cuh"
#include "math/Vector3.cuh"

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
        const Vector3& normal,
        const Vector3& lightDirection
    ) {
        float diffuse = fmaxf(
            0.0f,
            normal.dot(lightDirection)    //交点方向指向光源方向与法向量的点积
        );

        constexpr float ambient = 0.15f;

        float intensity = ambient + (1.0f - ambient) * diffuse;

        return Color(
            r * intensity,
            g * intensity,
            b * intensity
        );
    }

};


#endif //CUDA_ASCII_3D_RENDERER_COLOR_CUH
