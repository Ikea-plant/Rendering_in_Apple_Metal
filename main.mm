// 1. Native Apple Headers FIRST
#import <AppKit/AppKit.h>
#import <Metal/Metal.h>
#import <MetalKit/MetalKit.h>

// 2. metal-cpp Headers SECOND (Include QuartzCore for CA namespace)
#include <Metal/Metal.hpp>
#include <QuartzCore/QuartzCore.hpp>
#include <simd/simd.h>
#include <iostream>

// --- Shader Source ---
const char* shaderSource = R"(
#include <metal_stdlib>
using namespace metal;

struct VertexIn {
    float2 position;
    float3 color;
};

struct VertexOut {
    float4 position [[position]];
    float3 color;
};

struct Uniforms {
    float rotation;
};

vertex VertexOut vertexMain(uint vertexID [[vertex_id]],
                            constant VertexIn* vertices [[buffer(0)]],
                            constant Uniforms& uniforms [[buffer(1)]]) {
    VertexIn in = vertices[vertexID];

    float cosA = cos(uniforms.rotation);
    float sinA = sin(uniforms.rotation);

    float2 rotatedPos = float2(
        in.position.x * cosA - in.position.y * sinA,
        in.position.x * sinA + in.position.y * cosA
    );

    VertexOut out;
    out.position = float4(rotatedPos, 0.0, 1.0);
    out.color = in.color;
    return out;
}

fragment float4 fragmentMain(VertexOut in [[stage_in]]) {
    return float4(in.color, 1.0);
}
)";

struct Vertex {
    simd::float2 position;
    simd::float3 color;
};

struct Uniforms {
    float rotation;
};

// --- Custom MTKView Delegate ---
@interface MetalViewDelegate : NSObject <MTKViewDelegate>
@property (nonatomic, assign) MTL::Device* device;
@property (nonatomic, assign) MTL::CommandQueue* commandQueue;
@property (nonatomic, assign) MTL::RenderPipelineState* pipelineState;
@property (nonatomic, assign) MTL::Buffer* vertexBuffer;
@property (nonatomic, assign) MTL::Buffer* uniformBuffer;
@property (nonatomic, assign) float rotationAngle;
@end

@implementation MetalViewDelegate

- (instancetype)initWithDevice:(MTL::Device*)device {
    if ((self = [super init])) {
        _device = device;
        _commandQueue = _device->newCommandQueue();

        Vertex vertices[] = {
            { { -0.5f,  0.5f }, { 1.0f, 0.0f, 0.0f } },
            { { -0.5f, -0.5f }, { 0.0f, 1.0f, 0.0f } },
            { {  0.5f, -0.5f }, { 0.0f, 0.0f, 1.0f } },

            { { -0.5f,  0.5f }, { 1.0f, 0.0f, 0.0f } },
            { {  0.5f, -0.5f }, { 0.0f, 0.0f, 1.0f } },
            { {  0.5f,  0.5f }, { 1.0f, 1.0f, 0.0f } }
        };

        _vertexBuffer = _device->newBuffer(vertices, sizeof(vertices), MTL::ResourceStorageModeShared);
        _uniformBuffer = _device->newBuffer(sizeof(Uniforms), MTL::ResourceStorageModeShared);

        NS::Error* error = nullptr;
        NS::String* mslCode = NS::String::string(shaderSource, NS::UTF8StringEncoding);
        MTL::Library* library = _device->newLibrary(mslCode, nullptr, &error);

        auto vertFunc = library->newFunction(NS::String::string("vertexMain", NS::UTF8StringEncoding));
        auto fragFunc = library->newFunction(NS::String::string("fragmentMain", NS::UTF8StringEncoding));

        auto desc = MTL::RenderPipelineDescriptor::alloc()->init();
        desc->setVertexFunction(vertFunc);
        desc->setFragmentFunction(fragFunc);
        desc->colorAttachments()->object(0)->setPixelFormat(MTL::PixelFormatBGRA8Unorm);

        _pipelineState = _device->newRenderPipelineState(desc, &error);

        vertFunc->release();
        fragFunc->release();
        library->release();
        desc->release();
    }
    return self;
}

- (void)drawInMTKView:(MTKView *)view {
    _rotationAngle += 0.02f;
    Uniforms uniforms{ _rotationAngle };
    memcpy(_uniformBuffer->contents(), &uniforms, sizeof(Uniforms));

    @autoreleasepool {
        MTL::CommandBuffer* cppCmdBuffer = _commandQueue->commandBuffer();
        MTL::RenderPassDescriptor* renderPassDesc = (__bridge MTL::RenderPassDescriptor*)view.currentRenderPassDescriptor;

        if (renderPassDesc) {
            MTL::RenderCommandEncoder* encoder = cppCmdBuffer->renderCommandEncoder(renderPassDesc);
            encoder->setRenderPipelineState(_pipelineState);
            encoder->setVertexBuffer(_vertexBuffer, 0, 0);
            encoder->setVertexBuffer(_uniformBuffer, 0, 1);
            encoder->drawPrimitives(MTL::PrimitiveTypeTriangle, (NS::UInteger)0, (NS::UInteger)6);
            encoder->endEncoding();

            cppCmdBuffer->presentDrawable((__bridge CA::MetalDrawable*)view.currentDrawable);
        }

        cppCmdBuffer->commit();
    }
}

- (void)mtkView:(MTKView *)view drawableSizeWillChange:(CGSize)size {
    // Handle window resize events here if needed
}

@end

int main(int argc, char* argv[]) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        [NSApp setActivationPolicy:NSApplicationActivationPolicyRegular];

        NSRect frame = NSMakeRect(100, 100, 600, 600);
        NSWindow* window = [[NSWindow alloc] initWithContentRect:frame
                                                        styleMask:(NSWindowStyleMaskTitled | NSWindowStyleMaskClosable)
                                                          backing:NSBackingStoreBuffered
                                                            defer:NO];

        MTL::Device* device = MTL::CreateSystemDefaultDevice();
        MTKView* mtkView = [[MTKView alloc] initWithFrame:frame device:(__bridge id<MTLDevice>)device];
        [mtkView setColorPixelFormat:MTLPixelFormatBGRA8Unorm];

        MetalViewDelegate* delegate = [[MetalViewDelegate alloc] initWithDevice:device];
        [mtkView setDelegate:delegate];

        [window setContentView:mtkView];
        [window setTitle:@"Metal Rotating Square - CLion"];
        [window makeKeyAndOrderFront:nil];

        [NSApp activateIgnoringOtherApps:YES];
        [NSApp run];
    }
    return 0;
}