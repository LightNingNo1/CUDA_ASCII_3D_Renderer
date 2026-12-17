#ifndef CUDA_ASCII_3D_RENDERER_TRANSFORM_CUH
#define CUDA_ASCII_3D_RENDERER_TRANSFORM_CUH

#include "Vector3.cuh"
#include "Matrix3x3.cuh"


struct Transform {

    // 旋转矩阵
    Matrix3x3 rotation;

    // 平移向量
    Vector3 translation;

    // 默认构造，无变换
    __host__ __device__
    Transform()
        : rotation(Matrix3x3::identity()),
          translation(0.0f, 0.0f, 0.0f) {}

    // 指定旋转和平移
    __host__ __device__
    Transform(
        const Matrix3x3& rotation,
        const Vector3& translation
    ) : rotation(rotation),
        translation(translation) {}


    // 变换空间中的点
    __host__ __device__
    Vector3 transformPoint(
        const Vector3& point
    ) const {
        return rotation * point + translation;
    }


    // 变换方向向量
    __host__ __device__
    Vector3 transformDirection(
        const Vector3& direction
    ) const {
        return rotation * direction;
    }


    // 创建绕任意中心点的旋转变换
    __host__ __device__
    static Transform rotateAround(
        const Vector3& center,
        const Vector3& axis,
        float angle
    ) {
        Matrix3x3 R =
            Matrix3x3::rotationAxis(axis, angle);

        Vector3 T = center - R * center;

        return Transform(R, T);
    }
};


#endif