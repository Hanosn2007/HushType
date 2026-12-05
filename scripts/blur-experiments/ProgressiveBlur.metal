#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;


// Two separable Gaussian passes. SwiftUI invokes this once with (1, 0) and
// once with (0, 1); the radius is calculated per pixel from scroll-viewport y.
[[ stitchable ]]
half4 progressiveGaussianBlur(
    float2 position,
    SwiftUI::Layer layer,
    float2 contentOriginInViewport,
    float blurBandHeight,
    float2 direction,
    float maximumRadius)
{
    // `position` is local to the actual LazyVStack layer. Adding its measured
    // viewport origin makes the mask stay pinned to the scroll viewport.
    float viewportY = position.y + contentOriginInViewport.y;
    float t = clamp(viewportY / max(blurBandHeight, 0.001), 0.0, 1.0);
    // x=0 at the band bottom; x=1 at the top. Zero initial slope,
    // then continuously accelerating blur rather than an S-curve plateau.
    float progress = 1.0 - t;
    float eased = (exp(2.0 * progress) - 1.0 - 2.0 * progress) / (exp(2.0) - 3.0);
    float radius = maximumRadius * eased;
    if (radius < 0.05) { return layer.sample(position); }

    // Dense Gaussian quadrature: <= 0.5 pt spacing at the maximum 18 pt
    // support radius (one physical pixel on the target Retina display).
    // The old 9 taps left 4.5 pt gaps and could reproduce text as a grid.
    float4 color = float4(0.0);
    float totalWeight = 0.0;
    for (int i = -36; i <= 36; ++i) {
        float normalizedOffset = float(i) / 36.0;
        float weight = exp(-4.5 * normalizedOffset * normalizedOffset);
        color += float4(layer.sample(position + direction * normalizedOffset * radius)) * weight;
        totalWeight += weight;
    }
    return half4(color / totalWeight);
}
