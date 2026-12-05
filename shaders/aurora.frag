#version 440

// Dot field: the background of mickdonahue.io (js/fx.js, the dots-gl grid),
// ported to a fragment shader for Omarchy panels. A regular grid of soft
// monochrome dots, 7 px apart (in logical px), very dim, with three slow waves
// crossing it from different directions: where they meet the dots brighten,
// every dot sways a few px, and each one breathes slightly. The site's cursor,
// ripple and card effects are left out. Output is premultiplied alpha.

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
  mat4 qt_Matrix;
  float qt_Opacity;
  float time;       // seconds
  float intensity;  // overall strength, 1 = the site's level
  float dpr;        // device pixels per logical px
  vec4 tint;        // the one dot colour (monochrome)
};

float hash(vec2 p) {
  vec3 p3 = fract(vec3(p.xyx) * 0.1031);
  p3 += dot(p3, p3.yzx + 33.33);
  return fract((p3.x + p3.y) * p3.z);
}

void main() {
  float gap = 7.0;
  vec2 s = gl_FragCoord.xy / dpr;          // logical px
  vec2 cell = floor(s / gap);
  vec2 d1 = vec2(0.94, 0.34), d2 = vec2(-0.51, 0.86), d3 = vec2(-0.89, -0.45);
  float r = 0.75 * dpr;                     // dot radius, device px
  float sg = max(0.48, r * 0.6);
  float edge = min(1.0, r * r / (sg * sg) * 0.8);
  float best = 0.0;

  // A dot can sway into this pixel from a neighbouring cell, so look at 3x3.
  for (int j = -1; j <= 1; j++) {
    for (int i = -1; i <= 1; i++) {
      vec2 c = cell + vec2(float(i), float(j));
      vec2 s0 = (c + 0.5) * gap;
      float p1 = dot(s0, d1) * 0.016 - time * 0.85;
      float p2 = dot(s0, d2) * 0.011 - time * 0.55 + 1.7;
      float p3 = dot(s0, d3) * 0.023 - time * 1.2 + 4.1;
      float w = 0.5 * sin(p1) + 0.35 * sin(p2) + 0.25 * sin(p3);
      float a = 0.13 * max(0.0, 1.0 + 0.55 * w);
      vec2 sway = d1 * 0.5 * cos(p1) + d2 * 0.35 * cos(p2) + d3 * 0.25 * cos(p3);
      vec2 ripple = vec2(-d1.y, d1.x) * 0.5 * sin(p1) + vec2(-d2.y, d2.x) * 0.35 * sin(p2)
                  + vec2(-d3.y, d3.x) * 0.25 * sin(p3);
      vec2 pos = s0 + (sway * 0.6 + ripple) * 3.5;
      float rnd = hash(c);
      a *= 0.9 + 0.1 * sin(time * (0.7 + rnd * 0.9) + rnd * 40.0);
      float px = length(s - pos) * dpr;
      float k = exp(-px * px / (2.0 * sg * sg)) * edge;
      best = max(best, a * k);
    }
  }

  float alpha = clamp(best * intensity * qt_Opacity, 0.0, 1.0);
  fragColor = vec4(tint.rgb * alpha, alpha);
}
