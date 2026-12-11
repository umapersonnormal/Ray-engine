#!/usr/bin/env python3
"""Generates shaders/lang/en_us.lang and pt_br.lang (option names, comments, screens, profiles)."""
import os

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "shaders", "lang")

# key: (english name, english comment, portuguese name, portuguese comment)
OPTIONS = {
    "INFO": ("§bReality Engine §7v1.0", "Physically based shaderpack for Iris.", "§bReality Engine §7v1.0", "Shaderpack fisicamente baseado para o Iris."),
    "shadowMapResolution": ("Shadow Resolution", "Shadow map size. Higher = sharper, more VRAM.", "Resolução das Sombras", "Tamanho do shadow map. Maior = mais nítido, mais VRAM."),
    "shadowDistance": ("Shadow Distance", "Distance (blocks) covered by the shadow map.", "Distância das Sombras", "Distância (blocos) coberta pelo shadow map."),
    "sunPathRotation": ("Sun Path Tilt", "Tilt of the sun's path (degrees).", "Inclinação do Sol", "Inclinação da trajetória do sol (graus)."),
    "SHADOW_FILTER": ("Shadow Filter", "Hard PCF / soft PCF / PCSS (penumbra grows with blocker distance).", "Filtro de Sombra", "PCF duro / PCF suave / PCSS (penumbra cresce com a distância do oclusor)."),
    "SHADOW_SAMPLES": ("Shadow Samples", "Filter taps per pixel.", "Amostras de Sombra", "Amostras do filtro por pixel."),
    "SHADOW_SOFTNESS": ("Penumbra Size", "Apparent size of the sun for soft shadows.", "Tamanho da Penumbra", "Tamanho aparente do sol para sombras suaves."),
    "SHADOW_DISTORTION": ("Shadow Distortion", "Concentrates shadow resolution near the player.", "Distorção da Sombra", "Concentra a resolução da sombra perto do jogador."),
    "CONTACT_SHADOWS": ("Contact Shadows", "Screen-space ray-marched shadows for small details.", "Sombras de Contato", "Sombras por ray marching em espaço de tela para detalhes pequenos."),
    "CONTACT_SHADOW_STEPS": ("Contact Shadow Steps", "", "Passos da Sombra de Contato", ""),
    "COLORED_SHADOWS": ("Colored Shadows", "Light tinted by stained glass.", "Sombras Coloridas", "Luz tingida por vidro colorido."),
    "CLOUD_SHADOWS": ("Cloud Shadows", "Clouds shade the ground.", "Sombras das Nuvens", "Nuvens sombreiam o chão."),
    "SSGI": ("Screen-Space GI", "Monte-Carlo screen-space global illumination (bounce light). Off = SSAO.", "GI em Espaço de Tela", "Iluminação global Monte-Carlo em espaço de tela (luz rebatida). Desligado = SSAO."),
    "SSGI_RAYS": ("GI Rays", "Rays per pixel per frame.", "Raios de GI", "Raios por pixel por quadro."),
    "SSGI_STEPS": ("GI Ray Steps", "", "Passos do Raio de GI", ""),
    "SSGI_RADIUS": ("GI Radius", "Max ray length (blocks).", "Raio do GI", "Comprimento máximo do raio (blocos)."),
    "SSGI_BOUNCE_STRENGTH": ("Bounce Strength", "", "Intensidade do Rebote", ""),
    "GI_TEMPORAL_FRAMES": ("GI Temporal Frames", "Frames accumulated. More = less noise, slower response.", "Quadros Temporais do GI", "Quadros acumulados. Mais = menos ruído, resposta mais lenta."),
    "SSAO_SAMPLES": ("SSAO Samples", "Used when SSGI is off.", "Amostras de SSAO", "Usado quando o SSGI está desligado."),
    "VANILLA_AO_STRENGTH": ("Vanilla AO", "", "AO do Vanilla", ""),
    "SUN_ILLUMINANCE": ("Sun Intensity", "", "Intensidade do Sol", ""),
    "MOON_ILLUMINANCE": ("Moon Intensity", "", "Intensidade da Lua", ""),
    "SKY_LIGHT_STRENGTH": ("Sky Light", "", "Luz do Céu", ""),
    "BLOCKLIGHT_INTENSITY": ("Block Light", "Torches, lamps...", "Luz de Blocos", "Tochas, lâmpadas..."),
    "BLOCKLIGHT_TEMPERATURE": ("Block Light Temperature (K)", "Black-body colour temperature.", "Temperatura da Luz de Blocos (K)", "Temperatura de cor de corpo negro."),
    "EMISSIVE_STRENGTH": ("Emissive Strength", "", "Intensidade Emissiva", ""),
    "HANDHELD_LIGHT": ("Hand-held Light", "", "Luz na Mão", ""),
    "MIN_LIGHT": ("Minimum Light", "", "Luz Mínima", ""),
    "SUBSURFACE_SCATTERING": ("Subsurface Scattering", "Leaves / grass / snow translucency.", "Subsurface Scattering", "Translucidez de folhas / grama / neve."),
    "SSS_STRENGTH": ("SSS Strength", "", "Intensidade do SSS", ""),
    "PBR_MODE": ("PBR Mode", "Procedural: no resource pack needed. labPBR: use a labPBR 1.3 pack.", "Modo PBR", "Procedural: sem resource pack. labPBR: use um pacote labPBR 1.3."),
    "GENERATED_NORMALS": ("Generated Normals", "Relief derived from the texture luminance.", "Normais Geradas", "Relevo derivado da luminância da textura."),
    "GENERATED_NORMAL_STRENGTH": ("Generated Normal Strength", "", "Intensidade das Normais Geradas", ""),
    "NORMAL_MAP_STRENGTH": ("Normal Map Strength", "", "Intensidade do Normal Map", ""),
    "SPECULAR_REFLECTIONS": ("Specular Reflections", "", "Reflexos Especulares", ""),
    "RAIN_PUDDLES": ("Rain Puddles", "", "Poças de Chuva", ""),
    "PUDDLE_AMOUNT": ("Puddle Amount", "", "Quantidade de Poças", ""),
    "SNOW_SPARKLES": ("Snow / Sand Sparkles", "", "Brilho na Neve / Areia", ""),
    "SSR": ("Screen-Space Reflections", "Reflections of on-screen geometry (not full ray tracing).", "Reflexos em Espaço de Tela", "Reflexos da geometria visível na tela (não é ray tracing completo)."),
    "SSR_STEPS": ("SSR Steps", "", "Passos do SSR", ""),
    "SSR_REFINE_STEPS": ("SSR Refinement", "", "Refinamento do SSR", ""),
    "SSR_ROUGHNESS_CUTOFF": ("SSR Roughness Cutoff", "Rougher surfaces use sky reflections only.", "Limite de Rugosidade do SSR", "Superfícies mais ásperas usam só o reflexo do céu."),
    "REFLECTED_CLOUDS": ("Clouds in Reflections", "", "Nuvens nos Reflexos", ""),
    "WATER_WAVES": ("Water Waves", "", "Ondas da Água", ""),
    "WATER_WAVE_HEIGHT": ("Wave Height", "", "Altura das Ondas", ""),
    "WATER_WAVE_SPEED": ("Wave Speed", "", "Velocidade das Ondas", ""),
    "WATER_WAVE_OCTAVES": ("Wave Detail", "Number of wave frequencies.", "Detalhe das Ondas", "Número de frequências de onda."),
    "WATER_CAUSTICS": ("Caustics", "", "Cáusticas", ""),
    "WATER_REFRACTION": ("Refraction", "", "Refração", ""),
    "WATER_REFRACTION_STRENGTH": ("Refraction Strength", "", "Intensidade da Refração", ""),
    "WATER_ABSORPTION": ("Water Absorption", "", "Absorção da Água", ""),
    "WATER_SCATTERING": ("Water Scattering", "", "Dispersão na Água", ""),
    "WATER_USE_BIOME_COLOR": ("Biome Water Color", "", "Cor da Água por Bioma", ""),
    "RAIN_RIPPLES": ("Rain Ripples", "", "Ondulações da Chuva", ""),
    "VOLUMETRIC_LIGHT": ("Volumetric Light", "Ray-marched god rays and fog through the shadow map.", "Luz Volumétrica", "God rays e neblina por ray marching no shadow map."),
    "VL_STEPS": ("Volumetric Steps", "", "Passos Volumétricos", ""),
    "VL_DENSITY": ("Fog Density", "", "Densidade da Neblina", ""),
    "VL_ANISOTROPY": ("Scattering Anisotropy", "Forward scattering towards the sun (g).", "Anisotropia da Dispersão", "Dispersão para frente na direção do sol (g)."),
    "VL_NOISE": ("Fog Noise", "", "Ruído da Neblina", ""),
    "MORNING_FOG": ("Morning Mist", "", "Névoa da Manhã", ""),
    "RAIN_FOG": ("Rain Fog", "", "Neblina da Chuva", ""),
    "AERIAL_PERSPECTIVE": ("Aerial Perspective", "", "Perspectiva Atmosférica", ""),
    "BORDER_FOG": ("Border Fog", "", "Neblina de Borda", ""),
    "VOLUMETRIC_CLOUDS": ("Volumetric Clouds", "", "Nuvens Volumétricas", ""),
    "CLOUD_STEPS": ("Cloud Steps", "", "Passos das Nuvens", ""),
    "CLOUD_LIGHT_STEPS": ("Cloud Light Steps", "", "Passos de Luz das Nuvens", ""),
    "CLOUD_ALTITUDE": ("Cloud Altitude", "", "Altitude das Nuvens", ""),
    "CLOUD_THICKNESS": ("Cloud Thickness", "", "Espessura das Nuvens", ""),
    "CLOUD_COVERAGE": ("Cloud Coverage", "", "Cobertura de Nuvens", ""),
    "CLOUD_SPEED": ("Cloud Speed", "", "Velocidade das Nuvens", ""),
    "STARS": ("Stars", "", "Estrelas", ""),
    "STAR_AMOUNT": ("Star Amount", "", "Quantidade de Estrelas", ""),
    "SUN_SIZE": ("Sun Size", "", "Tamanho do Sol", ""),
    "MOON_SIZE": ("Moon Size", "", "Tamanho da Lua", ""),
    "WAVING_PLANTS": ("Waving Plants", "", "Plantas Balançando", ""),
    "WAVING_LEAVES": ("Waving Leaves", "", "Folhas Balançando", ""),
    "WIND_STRENGTH": ("Wind Strength", "", "Força do Vento", ""),
    "WIND_SPEED": ("Wind Speed", "", "Velocidade do Vento", ""),
    "RAIN_OPACITY": ("Rain Opacity", "", "Opacidade da Chuva", ""),
    "HALF_RES_EFFECTS": ("Effects Resolution", "GI, volumetrics and clouds at half resolution with depth-aware upsampling.", "Resolução dos Efeitos", "GI, volumetria e nuvens em meia resolução com reconstrução por profundidade."),
    "TAA": ("Temporal Anti-Aliasing", "", "Anti-Aliasing Temporal", ""),
    "TAA_BLEND": ("TAA Blend", "Lower = smoother, more ghosting.", "Mistura do TAA", "Menor = mais suave, mais rastro."),
    "TAA_SHARPEN": ("Sharpening", "", "Nitidez", ""),
    "BLOOM": ("Bloom", "", "Bloom", ""),
    "BLOOM_STRENGTH": ("Bloom Strength", "", "Intensidade do Bloom", ""),
    "AUTO_EXPOSURE": ("Auto Exposure", "", "Exposição Automática", ""),
    "EXPOSURE_BIAS": ("Exposure Compensation (EV)", "", "Compensação de Exposição (EV)", ""),
    "EXPOSURE_SPEED": ("Exposure Adaptation Speed", "", "Velocidade de Adaptação", ""),
    "MANUAL_EXPOSURE": ("Manual Exposure (EV)", "Used when auto exposure is off.", "Exposição Manual (EV)", "Usada com a exposição automática desligada."),
    "DEPTH_OF_FIELD": ("Depth of Field", "", "Profundidade de Campo", ""),
    "DOF_APERTURE": ("Aperture", "", "Abertura", ""),
    "DOF_SAMPLES": ("DOF Samples", "", "Amostras do DOF", ""),
    "MOTION_BLUR": ("Motion Blur", "", "Desfoque de Movimento", ""),
    "MOTION_BLUR_STRENGTH": ("Motion Blur Strength", "", "Intensidade do Desfoque", ""),
    "TONEMAP": ("Tone Mapping", "", "Tone Mapping", ""),
    "COLOR_SATURATION": ("Saturation", "", "Saturação", ""),
    "COLOR_CONTRAST": ("Contrast", "", "Contraste", ""),
    "WHITE_BALANCE": ("White Balance (K)", "", "Balanço de Branco (K)", ""),
    "VIGNETTE": ("Vignette", "", "Vinheta", ""),
    "PURKINJE_SHIFT": ("Night Vision Shift (Purkinje)", "Blue, desaturated vision in very low light.", "Visão Noturna (Purkinje)", "Visão azulada e dessaturada com pouca luz."),
}

VALUES = {
    "SHADOW_FILTER": {0: ("Hard", "Duro"), 1: ("Soft PCF", "PCF Suave"), 2: ("PCSS", "PCSS")},
    "PBR_MODE": {0: ("Procedural", "Procedural"), 1: ("labPBR", "labPBR")},
    "HALF_RES_EFFECTS": {0: ("Full", "Completa"), 1: ("Half", "Metade")},
    "TONEMAP": {0: ("ACES (fitted)", "ACES (ajustado)"), 1: ("Filmic (Hable)", "Fílmico (Hable)"), 2: ("Reinhard-Jodie", "Reinhard-Jodie")},
}

SCREENS = {
    "LIGHTING": ("Lighting", "Iluminação"), "SHADOWS": ("Shadows", "Sombras"),
    "GI": ("Global Illumination", "Iluminação Global"), "WATER": ("Water & Reflections", "Água e Reflexos"),
    "ATMOSPHERE": ("Atmosphere & Volumetrics", "Atmosfera e Volumetria"), "CLOUDS": ("Clouds", "Nuvens"),
    "MATERIALS": ("Materials (PBR)", "Materiais (PBR)"), "VEGETATION": ("Vegetation & Weather", "Vegetação e Clima"),
    "CAMERA": ("Camera & Post-Processing", "Câmera e Pós-Processamento"), "PERFORMANCE": ("Performance", "Desempenho"),
}
PROFILES = {"PERFORMANCE": ("Performance", "Desempenho"), "HIGH": ("High", "Alto"), "ULTRA": ("Ultra", "Ultra")}


def write(lang, idx):
    lines = []
    for k, (n_en, c_en, n_pt, c_pt) in OPTIONS.items():
        name, comment = (n_en, c_en) if idx == 0 else (n_pt, c_pt)
        lines.append(f"option.{k}={name}")
        if comment:
            lines.append(f"option.{k}.comment={comment}")
    for k, vals in VALUES.items():
        for v, names in vals.items():
            lines.append(f"value.{k}.{v}={names[idx]}")
    for k, names in SCREENS.items():
        lines.append(f"screen.{k}={names[idx]}")
    for k, names in PROFILES.items():
        lines.append(f"profile.{k}={names[idx]}")
    lines.append("profile.comment=" + ("Quality preset" if idx == 0 else "Predefinição de qualidade"))
    with open(os.path.join(OUT, f"{lang}.lang"), "w", encoding="utf-8", newline="\n") as fh:
        fh.write("\n".join(lines) + "\n")


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    # Minecraft language codes are lowercase (en_us, pt_br); OptiFine's example is lang/en_us.lang
    write("en_us", 0)
    write("pt_br", 1)
    print("lang files written")
