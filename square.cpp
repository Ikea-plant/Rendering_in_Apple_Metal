#define NS_PRIVATE_IMPLEMENTATION
#define MTL_PRIVATE_IMPLEMENTATION
#include <Metal/Metal.hpp>
#include <simd/simd.h>
#include <iostream>

struct Vertex {
    simd::float2 position;
    simd::float3 color;
};

struct Uniforms {
    float rotation;
};

class MetalRenderer {
public:
    MTL::Device* device;
    MTL::CommandQueue* commandQueue;
    MTL::RenderPipelineState* pipelineState;
    MTL::Buffer* vertexBuffer;
    MTL::Buffer* uniformBuffer;
    float rotationAngle = 0.0f;

    MetalRenderer() {
        // 1. Acquire default GPU device
        device = MTL::CreateSystemDefaultDevice();
        commandQueue = device->newCommandQueue();

        // 2. Define vertices for a square (2 triangles) with corner colors
        Vertex vertices[] = {
            // Triangle 1
            { { -0.5f,  0.5f }, { 1.0f, 0.0f, 0.0f } }, // Top-Left (Red)
            { { -0.5f, -0.5f }, { 0.0f, 1.0f, 0.0f } }, // Bottom-Left (Green)
            { {  0.5f, -0.5f }, { 0.0f, 0.0f, 1.0f } }, // Bottom-Right (Blue)

            // Triangle 2
            { { -0.5f,  0.5f }, { 1.0f, 0.0f, 0.0f } }, // Top-Left (Red)
            { {  0.5f, -0.5f }, { 0.0f, 0.0f, 1.0f } }, // Bottom-Right (Blue)
            { {  0.5f,  0.5f }, { 1.0f, 1.0f, 0.0f } }  // Top-Right (Yellow)
        };

        vertexBuffer = device->newBuffer(vertices, sizeof(vertices), MTL::ResourceStorageModeShared);
        uniformBuffer = device->newBuffer(sizeof(Uniforms), MTL::ResourceStorageModeShared);

        // 3. Compile MSL shaders & build pipeline state
        NS::Error* error = nullptr;
        NS::String* mslCode = NS::String::string(shaderSource, NS::UTF8StringEncoding);
        MTL::Library* library = device->newLibrary(mslCode, nullptr, &error);

        if (!library) {
            std::cerr << "Failed to compile shader: "
                      << error->localizedDescription()->utf8String() << std::endl;
            return;
        }

        auto vertFunc = library->newFunction(NS::String::string("vertexMain", NS::UTF8StringEncoding));
        auto fragFunc = library->newFunction(NS::String::string("fragmentMain", NS::UTF8StringEncoding));

        auto desc = MTL::RenderPipelineDescriptor::alloc()->init();
        desc->setVertexFunction(vertFunc);
        desc->setFragmentFunction(fragFunc);
        desc->colorAttachments()->object(0)->setPixelFormat(MTL::PixelFormatBGRA8Unorm);

        pipelineState = device->newRenderPipelineState(desc, &error);

        // Cleanup intermediate descriptors
        vertFunc->release();
        fragFunc->release();
        library->release();
        desc->release();
    }

    // 4. Render Frame Function (Call inside your native window / CADataLayer loop)
    void drawFrame(CA::MetalDrawable* drawable, MTL::RenderPassDescriptor* renderPassDesc) {
        // Update angle uniform
        rotationAngle += 0.02f;
        Uniforms uniforms{ rotationAngle };
        memcpy(uniformBuffer->contents(), &uniforms, sizeof(Uniforms));

        // Create command buffer and encoder
        MTL::CommandBuffer* cmdBuffer = commandQueue->commandBuffer();
        MTL::RenderCommandEncoder* encoder = cmdBuffer->renderCommandEncoder(renderPassDesc);

        // Set state and draw
        encoder->setRenderPipelineState(pipelineState);
        encoder->setVertexBuffer(vertexBuffer, 0, 0);
        encoder->setVertexBuffer(uniformBuffer, 0, 1);

        encoder->drawPrimitives(MTL::PrimitiveTypeTriangle, (NS::UInteger)0, (NS::UInteger)6);

        encoder->endEncoding();
        cmdBuffer->presentDrawable(drawable);
        cmdBuffer->commit();
    }

    ~MetalRenderer() {
        vertexBuffer->release();
        uniformBuffer->release();
        pipelineState->release();
        commandQueue->release();
        device->release();
    }
};