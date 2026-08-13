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

    // Apply 2D rotation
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