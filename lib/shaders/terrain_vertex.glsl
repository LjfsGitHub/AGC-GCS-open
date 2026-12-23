#version 300 es

// 顶点着色器 - 地形渲染
// 输入属性
layout(location = 0) in vec3 aPosition;  // 顶点位置
layout(location = 1) in vec2 aTexCoord;   // 纹理坐标
layout(location = 2) in vec3 aNormal;     // 法线

// 输出到片段着色器
out vec2 vTexCoord;
out vec3 vNormal;
out vec3 vPosition;
out vec3 vWorldPosition;

// 统一变量
uniform mat4 uModelMatrix;      // 模型矩阵
uniform mat4 uViewMatrix;        // 视图矩阵
uniform mat4 uProjectionMatrix;  // 投影矩阵
uniform mat4 uNormalMatrix;      // 法线矩阵

void main() {
    // 世界空间位置
    vec4 worldPos = uModelMatrix * vec4(aPosition, 1.0);
    vWorldPosition = worldPos.xyz;
    
    // 视图空间位置
    vec4 viewPos = uViewMatrix * worldPos;
    vPosition = viewPos.xyz;
    
    // 裁剪空间位置
    gl_Position = uProjectionMatrix * viewPos;
    
    // 传递纹理坐标
    vTexCoord = aTexCoord;
    
    // 传递法线（世界空间）
    vNormal = normalize(mat3(uNormalMatrix) * aNormal);
}
