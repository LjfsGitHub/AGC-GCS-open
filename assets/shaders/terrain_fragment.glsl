#version 300 es

precision mediump float;

// 片段着色器 - 地形渲染
// 输入（从顶点着色器）
in vec2 vTexCoord;
in vec3 vNormal;
in vec3 vPosition;
in vec3 vWorldPosition;

// 输出
out vec4 fragColor;

// 统一变量
uniform sampler2D uTerrainTexture;  // 地形纹理
uniform vec3 uLightDirection;       // 光照方向
uniform vec3 uLightColor;           // 光照颜色
uniform float uAmbientStrength;     // 环境光强度
uniform float uDiffuseStrength;     // 漫反射强度
uniform bool uUseTexture;           // 是否使用纹理

void main() {
    vec3 normal = normalize(vNormal);
    
    // 计算光照
    vec3 lightDir = normalize(-uLightDirection);
    float diff = max(dot(normal, lightDir), 0.0);
    vec3 diffuse = uDiffuseStrength * diff * uLightColor;
    vec3 ambient = uAmbientStrength * uLightColor;
    
    // 基础颜色
    vec3 baseColor;
    if (uUseTexture) {
        baseColor = texture(uTerrainTexture, vTexCoord).rgb;
    } else {
        // 根据高度着色（绿色到棕色）
        float height = vWorldPosition.y;
        float normalizedHeight = (height + 100.0) / 2000.0; // 假设高度范围 -100 到 1900
        normalizedHeight = clamp(normalizedHeight, 0.0, 1.0);
        
        // 低海拔：绿色，高海拔：棕色
        vec3 lowColor = vec3(0.2, 0.6, 0.2);  // 绿色
        vec3 highColor = vec3(0.6, 0.4, 0.2); // 棕色
        baseColor = mix(lowColor, highColor, normalizedHeight);
    }
    
    // 应用光照
    vec3 finalColor = (ambient + diffuse) * baseColor;
    
    fragColor = vec4(finalColor, 1.0);
}
