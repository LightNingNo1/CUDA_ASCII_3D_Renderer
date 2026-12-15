//
// Created by 14427 on 2026/12/15.
//

#ifndef CUDA_ASCII_3D_RENDERER_AOSAMPLE_CUH
#define CUDA_ASCII_3D_RENDERER_AOSAMPLE_CUH

#include <array>
#include <cmath>

#include "math/Vector3.cuh"
#include <cuda_runtime.h>
#include "utils/CudaCheck.cuh"

class AOSampler {
public:

    // AO 采样数量
    static constexpr int SAMPLE_COUNT = 64;

private:

    // 局部坐标系中的采样方向
    std::array<Vector3, SAMPLE_COUNT> directions;

public:

    // 构造函数
    AOSampler() {
        generate();
    }

    // 获取采样方向数组首地址
    const Vector3* data() const {
        return directions.data();
    }

    // 获取采样数量
    int size() const {
        return SAMPLE_COUNT;
    }

    // 读取指定采样方向
    const Vector3& operator[](int index) const {
        return directions[index];
    }

private:

    // 生成采样方向
    void generate() {
        constexpr float goldenAngle = 2.39996323f;

        for (int i = 0; i < SAMPLE_COUNT; ++i) {

            float u = (static_cast<float>(i) + 0.5f) / SAMPLE_COUNT;

            float phi = static_cast<float>(i) * goldenAngle;

            float r = sqrtf(u);

            float x = r * cosf(phi);
            float y = r * sinf(phi);
            float z = sqrtf(1.0f - u);

            directions[i] = Vector3(x, y, z);
        }

    }
};

// GPU 常量内存中的 AO 采样方向
static __constant__ float3
    deviceAODirections[AOSampler::SAMPLE_COUNT];

// CPU -> GPU 上传 AO 采样方向
inline void uploadAOSamples(const AOSampler& sampler) {

    // CPU 临时传输数组
    float3 hostDirections[AOSampler::SAMPLE_COUNT];

    // Vector3 转换为 float3
    for (int i = 0; i < sampler.size(); ++i) {

        const Vector3& v = sampler[i];

        hostDirections[i] = make_float3(
            v.x,
            v.y,
            v.z
        );
    }

    // 上传至 GPU 常量内存
    CHECK(cudaMemcpyToSymbol(
        deviceAODirections,
        hostDirections,
        sizeof(hostDirections),
        0,
        cudaMemcpyHostToDevice
    ));
}


#endif //CUDA_ASCII_3D_RENDERER_AOSAMPLE_CUH
