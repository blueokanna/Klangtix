#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
uniform sampler2D uBackdrop;
out vec4 fragColor;

void main() {
  vec2 p = FlutterFragCoord().xy - 0.5 * uSize;
  float r = max(1.0, uSize.y * 0.5);
  float arm = max(0.0, 0.5 * uSize.x - r);
  vec2 normal = vec2(p.x - clamp(p.x, -arm, arm), p.y) / r;
  float d = clamp(length(normal), 0.0, 1.0);
  float refraction = smoothstep(0.42, 1.0, d);
  vec2 uv = (p - normal * r * (0.042 + 0.23 * refraction)) / uSize + 0.5;
#ifdef IMPELLER_TARGET_OPENGLES
  uv.y = 1.0 - uv.y;
#endif
  vec4 surface = texture(uBackdrop, clamp(uv, vec2(0.0), vec2(1.0)));
  float edge = pow(d, 14.0) * (0.06 + 0.18 * max(0.0, dot(normal, vec2(-0.45, -0.89))));
  fragColor = vec4(mix(surface.rgb, vec3(surface.a), edge), surface.a);
}
