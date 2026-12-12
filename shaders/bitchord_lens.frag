#include <flutter/runtime_effect.glsl>

// Rounded capsule refraction, following the source shader used by BitChord's
// GlassSelectionPill. The backdrop is supplied by Flutter's ImageFilter shader.
uniform vec2 u_size;
uniform float u_refraction_height;
uniform float u_refraction_amount;
uniform float u_depth_effect;
uniform float u_chromatic_aberration;
uniform float u_saturation;
uniform sampler2D u_texture_input;

out vec4 frag_color;

float sdRoundedRect(vec2 p, vec2 halfSize, float radius) {
  vec2 q = abs(p) - (halfSize - vec2(radius));
  return length(max(q, 0.0)) - radius + min(max(q.x, q.y), 0.0);
}

vec2 roundedRectGradient(vec2 p, vec2 halfSize, float radius) {
  vec2 q = abs(p) - (halfSize - vec2(radius));
  if (q.x >= 0.0 || q.y >= 0.0) {
    return sign(p) * normalize(max(q, 0.0));
  }
  float gx = step(q.y, q.x);
  return sign(p) * vec2(gx, 1.0 - gx);
}

vec2 uvFor(vec2 point) {
  vec2 uv = clamp(point / u_size, vec2(0.0), vec2(1.0));
#ifdef IMPELLER_TARGET_OPENGLES
  uv.y = 1.0 - uv.y;
#endif
  return uv;
}

vec3 sampleGlass(vec2 point) {
  vec3 color = texture(u_texture_input, uvFor(point)).rgb;
  float luminance = dot(color, vec3(0.2126, 0.7152, 0.0722));
  return clamp(vec3(luminance) + (color - vec3(luminance)) * u_saturation, 0.0, 1.0);
}

void main() {
  vec2 point = FlutterFragCoord().xy;
  vec2 halfSize = u_size * 0.5;
  vec2 centered = point - halfSize;
  float radius = min(halfSize.x, halfSize.y);
  float sd = sdRoundedRect(centered, halfSize, radius);

  if (u_refraction_height <= 0.0 || -sd >= u_refraction_height) {
    frag_color = vec4(sampleGlass(point), 1.0);
    return;
  }

  sd = min(sd, 0.0);
  float x = clamp(1.0 - (-sd / u_refraction_height), 0.0, 1.0);
  float lensCurve = 1.0 - sqrt(max(0.0, 1.0 - x * x));
  float displacement = lensCurve * u_refraction_amount;
  vec2 gradient = normalize(roundedRectGradient(centered, halfSize, radius * 1.5)
      + u_depth_effect * normalize(centered + vec2(0.0001)));
  vec2 refracted = point + displacement * gradient;
  float dispersion = u_chromatic_aberration
      * (centered.x * centered.y) / max(1.0, halfSize.x * halfSize.y);
  vec2 split = displacement * gradient * dispersion;

  vec3 red = sampleGlass(refracted + split);
  vec3 orange = sampleGlass(refracted + split * (2.0 / 3.0));
  vec3 yellow = sampleGlass(refracted + split * (1.0 / 3.0));
  vec3 green = sampleGlass(refracted);
  vec3 cyan = sampleGlass(refracted - split * (1.0 / 3.0));
  vec3 blue = sampleGlass(refracted - split * (2.0 / 3.0));
  vec3 purple = sampleGlass(refracted - split);

  vec3 color = vec3(0.0);
  color.r += red.r / 3.5;
  color.r += orange.r / 3.5;
  color.r += yellow.r / 3.5;
  color.r += purple.r / 7.0;
  color.g += orange.g / 7.0;
  color.g += yellow.g / 3.5;
  color.g += green.g / 3.5;
  color.g += cyan.g / 3.5;
  color.b += cyan.b / 3.0;
  color.b += blue.b / 3.0;
  color.b += purple.b / 3.0;
  frag_color = vec4(clamp(color, 0.0, 1.0), 1.0);
}
