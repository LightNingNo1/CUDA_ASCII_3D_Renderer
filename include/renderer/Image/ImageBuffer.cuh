//
// Created by 14427 on 2026/12/1.
//

#ifndef CUDA_ASCII_3D_RENDERER_IMAGEBUFFER_CUH
#define CUDA_ASCII_3D_RENDERER_IMAGEBUFFER_CUH
#include <fstream>
#include <stdexcept>
#include <vector>

#include "Pixel.cuh"


class ImageBuffer {
private:
    int width;
    int height;

    std::vector<Pixel> pixels;

public:
    ImageBuffer(int width, int height):
    width(width), height(height), pixels(static_cast<size_t>(width) * height) {
        if (width <= 0 || height <= 0) {
            throw std::invalid_argument("图片参数无效");
        }
    }

    //获取图像长宽
    int getWidth() const { return width; }
    int getHeight() const { return height; }

    //获取图像大小（单位：像素）
    size_t size() const { return pixels.size(); }

    //获取像素数组
    Pixel* data() { return pixels.data(); }

    //获取像素数组（只读）
    const Pixel* data_r() const { return pixels.data(); }

    void setPixel(int x, int y, const Pixel& color) {
        if (x < 0 || x >= width || y < 0 || y >= height) {
            throw std::out_of_range("像素位置超出范围");
        }

        pixels[x + static_cast<size_t>(y) * width] = color;
    }

    //获取指定位置像素（只读）
    const Pixel& getPixel(int x, int y) const {
        if (x < 0 || x >= width || y < 0 || y >= height) {
            throw std::out_of_range("像素位置超出范围");
        }

        return pixels[x + static_cast<size_t>(y) * width];
    }

    // 保存为 PPM P3 格式
    bool savePPM(const std::string& filename) const {
        std::ofstream file(filename);

        if (!file.is_open()) {
            return false;
        }

        file << "P3\n";
        file << width << " " << height << "\n";
        file << "255\n";

        for (int y = 0; y < height; ++y) {
            for (int x = 0; x < width; ++x) {
                const Pixel& pixel =
                    pixels[static_cast<size_t>(y) * width + x];

                file << static_cast<int>(pixel.r) << " "
                     << static_cast<int>(pixel.g) << " "
                     << static_cast<int>(pixel.b) << "\n";
            }
        }

        return file.good();
    }

};


#endif //CUDA_ASCII_3D_RENDERER_IMAGEBUFFER_CUH
