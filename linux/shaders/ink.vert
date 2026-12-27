#version 440
layout(location = 0) in vec2 place;
layout(location = 1) in vec2 spot;
layout(location = 2) in vec4 tint;
layout(location = 0) out vec2 at;
layout(location = 1) out vec4 color;
layout(std140, binding = 0) uniform buf { mat4 qt_Matrix; float qt_Opacity; };
void main() {
    at = spot;
    color = tint;
    gl_Position = qt_Matrix * vec4(place, 0.0, 1.0);
}
