"""
Test scenes for the offline harness: camera, time of day, weather and the uniforms Iris would
provide for them (computed exactly the way the shaders expect: view-space celestial positions
of length 100, previous-frame matrices, eye brightness from the light map, etc.).
"""
import math

import numpy as np

from pipeline import look_rotation, ortho, perspective, translate
import world as W

SUN_PATH_ROTATION = -25.0


def celestial_dirs(sun_angle):
    """World-space sun direction. sunAngle 0 = sunrise (east, +X), 0.25 = noon."""
    th = sun_angle * 2 * math.pi
    r = math.radians(SUN_PATH_ROTATION)
    sun = np.array([math.cos(th), math.sin(th) * math.cos(r), math.sin(th) * math.sin(r)])
    return sun / np.linalg.norm(sun), -sun / np.linalg.norm(sun)


class Scene:
    def __init__(self, name, cam, target, sun_angle, rain=0.0, wetness=None, moon_phase=0, snow=0.0,
                 held_light=0, fov=70.0, desc="", thunder=0.0, cloud_time=0.0):
        self.name = name
        self.camera_pos = np.array(cam, np.float64)
        self.target = np.array(target, np.float64)
        self.sun_angle = sun_angle
        self.rain = rain
        self.wetness = rain if wetness is None else wetness
        self.moon_phase = moon_phase
        self.snow = snow
        self.held_light = held_light
        self.fov = fov
        self.desc = desc
        self.thunder = thunder
        self.frame = 0
        self.time0 = 120.0 + cloud_time
        self.prev = None
        self.center_depth = 0.99
        self.has_shadows = True
        self.world_info = None
        self.extras = False
        self.entity_color = (0.0, 0.0, 0.0, 0.0)

    def eye_info(self, world, sky, block):
        x, y, z = [int(math.floor(c)) for c in self.camera_pos]
        b = world[x, y, z]
        return int(block[x, y, z]) * 16, int(sky[x, y, z]) * 16, 1 if b == W.WATER else 0

    def set_world(self, world, sky, block):
        self.eye = self.eye_info(world, sky, block)

    def uniforms(self, pipe):
        w, h = pipe.w, pipe.h
        aspect = w / h
        near, far = 0.05, 192.0
        proj = perspective(self.fov, aspect, near, far * 4.0)
        fwd = self.target - self.camera_pos
        mv = look_rotation(fwd)
        sun, moon = celestial_dirs(self.sun_angle)
        light = sun if sun[1] > -0.02 else moon
        # Shadow matrices: orthographic view along the light, centred on the camera.
        dist = pipe.shadow_dist
        up = (0, 1, 0) if abs(light[1]) < 0.99 else (0, 0, 1)
        smv = look_rotation(-light, up=(0.0, 0.0, 1.0)) @ translate(-light * 160.0)
        sproj = ortho(-dist, dist, -dist, dist, 0.05, 320.0)
        r3 = mv[:3, :3]
        t = self.time0 + self.frame / 60.0
        U = {
            "gbufferModelView": mv, "gbufferModelViewInverse": np.linalg.inv(mv),
            "gbufferProjection": proj, "gbufferProjectionInverse": np.linalg.inv(proj),
            "shadowModelView": smv, "shadowModelViewInverse": np.linalg.inv(smv),
            "shadowProjection": sproj, "shadowProjectionInverse": np.linalg.inv(sproj),
            "cameraPosition": tuple(self.camera_pos), "eyeAltitude": float(self.camera_pos[1]),
            "sunPosition": tuple(r3 @ sun * 100.0), "moonPosition": tuple(r3 @ moon * 100.0),
            "shadowLightPosition": tuple(r3 @ light * 100.0), "upPosition": tuple(r3 @ np.array([0, 1, 0]) * 100.0),
            "frameTimeCounter": float(t % 3600.0), "frameTime": 1.0 / 60.0, "frameCounter": int(self.frame),
            "worldTime": int((self.sun_angle * 24000) % 24000), "moonPhase": int(self.moon_phase),
            "sunAngle": float(self.sun_angle), "rainStrength": float(self.rain), "wetness": float(self.wetness),
            "thunderStrength": float(self.thunder), "isEyeInWater": int(self.eye[2]),
            "eyeBrightnessSmooth": ("ivec2", (self.eye[0], self.eye[1])),
            "viewWidth": float(w), "viewHeight": float(h), "aspectRatio": float(aspect), "near": near, "far": far,
            "nightVision": 0.0, "blindness": 0.0, "darknessFactor": 0.0,
            "heldBlockLightValue": int(self.held_light), "heldBlockLightValue2": 0,
            "centerDepthSmooth": float(self.center_depth),
            "skyColor": (0.47, 0.65, 1.0), "fogColor": (0.65, 0.75, 0.9),
            "atlasSize": ("ivec2", pipe.atlas_size), "entityColor": (0.0, 0.0, 0.0, 0.0),
            "snowBiome": float(self.snow),
        }
        if self.prev is None:
            self.prev = (mv, proj, tuple(self.camera_pos))
        U["gbufferPreviousModelView"] = self.prev[0]
        U["gbufferPreviousProjection"] = self.prev[1]
        U["previousCameraPosition"] = self.prev[2]
        return U

    def end_frame(self, U):
        self.prev = (U["gbufferModelView"], U["gbufferProjection"], tuple(self.camera_pos))
        self.frame += 1


def ground(world, x, z):
    import world as Wm
    for y in range(world.shape[1] - 1, 0, -1):
        if world[x, y, z] in Wm.OPAQUE or world[x, y, z] == Wm.WATER:
            return y + 1
    return 64


def clearing(world, x0, z0, r=24):
    """Nearest column around (x0, z0) with free space (no leaves/logs) 3 blocks around the eye."""
    import world as Wm
    best = None
    for d in range(0, r):
        for dx in range(-d, d + 1):
            for dz in (-d, d) if abs(dx) != d else range(-d, d + 1):
                x, z = x0 + dx, z0 + dz
                g = ground(world, x, z)
                box = world[x - 2:x + 3, g:g + 4, z - 2:z + 3]
                if box.size and not np.isin(box, [Wm.LEAVES, Wm.LOG]).any():
                    return (x + 0.5, g + 1.65, z + 0.5)
    return (x0 + 0.5, ground(world, x0, z0) + 1.65, z0 + 0.5)


def under_canopy(world, x0, z0, r=30):
    """Column with leaves 3-8 blocks above the eye but free space around the eye."""
    import world as Wm
    for d in range(0, r):
        for dx in range(-d, d + 1):
            for dz in (-d, d) if abs(dx) != d else range(-d, d + 1):
                x, z = x0 + dx, z0 + dz
                g = ground(world, x, z)
                eye = world[x - 1:x + 2, g:g + 3, z - 1:z + 2]
                above = world[x - 2:x + 3, g + 3:g + 9, z - 2:z + 3]
                if eye.size and not np.isin(eye, [Wm.LEAVES, Wm.LOG]).any() and (above == Wm.LEAVES).sum() > 25:
                    return (x + 0.5, g + 1.65, z + 0.5)
    return clearing(world, x0, z0)


def _extra(sc, entity_color=(0.0, 0.0, 0.0, 0.0)):
    sc.extras = True
    sc.entity_color = entity_color
    return sc


def scenes(info, world=None):
    hx, hy, hz = info["house"]
    f1 = clearing(world, 40, 150) if world is not None else (40, 76, 150)
    f2 = under_canopy(world, 50, 140) if world is not None else (30, 72, 170)
    return [
        Scene("01_forest_sunlight", f1, (f1[0] + 20, f1[1] - 2, f1[2] - 25), 0.20,
              desc="Forest in late-morning sun: PCSS shadows, leaf SSS, SSGI bounce"),
        Scene("02_forest_godrays", f2, (f2[0] + 40, f2[1] + 9, f2[2] - 6), 0.045,
              desc="Low morning sun behind trees: volumetric light shafts + morning mist"),
        Scene("03_lake_reflections", (hx - 10, 68, hz + 46), (hx + 2, 66, hz + 10), 0.32,
              desc="Lake: SSR of house/trees, refraction, absorption, sky reflection"),
        Scene("04_ocean_waves", (150, 67.5, 150), (190, 63, 190), 0.38,
              desc="Open water toward the low sun: waves, sun glint, Fresnel"),
        Scene("05_dark_cave", (37, 71, 46), (60, 69, 63), 0.25, held_light=14,
              desc="Cave with torches and the player holding a torch"),
        Scene("06_house_lights_night", (hx + 4, hy + 2, hz + 16), (hx + 4, hy + 1, hz + 3), 0.62, moon_phase=0,
              desc="House with glowstone and torches at night"),
        Scene("07_sunrise", (90, 76, 170), (140, 74, 150), 0.005,
              desc="Sunrise: Rayleigh/Mie scattering, warm low light"),
        Scene("08_sunset", (100, 76, 70), (40, 73, 100), 0.495,
              desc="Sunset: red horizon, long shadows, aerial perspective"),
        Scene("09_night_moon", (100, 72, 150), (130, 90, 140), 0.70, moon_phase=2,
              desc="Night with crescent moon, stars, moonlight shadows"),
        Scene("10_rain", (hx - 8, hy + 2, hz + 28), (hx + 4, hy + 1, hz + 3), 0.27, rain=1.0,
              desc="Rain: overcast sky, wet surfaces, puddles, ripples, fog"),
        Scene("11_snow", (130, 82, 75), (155, 76, 40), 0.22, rain=0.6, wetness=0.0, snow=1.0,
              desc="Snowy plateau with frozen lake: snow material, sparkles, ice"),
        Scene("12_wet_surfaces", (hx - 6, hy + 2, hz + 20), (hx + 4, hy, hz + 4), 0.30, rain=0.0, wetness=1.0,
              desc="Sun after rain: wet darkened materials, puddle reflections"),
        Scene("14_underwater", (96.5, 60.5, 112.5), (110, 66, 100), 0.27,
              desc="Extra: camera under water - Snell's window, total internal reflection, shafts"),
        _extra(Scene("15_extras_night", (hx + 1.5, hy + 3.2, hz + 17.5), (hx + 1, hy + 0.5, hz + 4), 0.66,
                     held_light=14, moon_phase=0,
                     desc="Extra: lava light, beacon beam, particles, entity with glowing eyes, hand + torch, "
                          "held stained glass, block outline and cracks")),
        _extra(Scene("16_extras_day", (hx + 1.5, hy + 3.2, hz + 17.5), (hx + 1, hy + 0.5, hz + 4), 0.22,
                     desc="Extra: same objects by day, entity hurt flash (entityColor)"), (1.0, 0.0, 0.0, 0.35)),
        Scene("13_cloudscape", (90, 80, 150), (140, 105, 120), 0.17,
              desc="Extra: volumetric cumulus clouds in the afternoon sky"),
    ]


def weather_mesh(cam, t, kind="rain"):
    """Vertical streak quads around the camera, like vanilla weather rendering."""
    u0, v0, s = W.tile_uv(W.TILE["rain"])
    pos, nrm, col, uv, lm, mid, ent, tan = [], [], [], [], [], [], [], []
    cx, cy, cz = [int(c) for c in cam]
    rng = np.random.default_rng(5)
    for dx in range(-8, 9):
        for dz in range(-8, 9):
            if dx * dx + dz * dz > 64:
                continue
            x, z = cx + dx + 0.5, cz + dz + 0.5
            for (ax, az, bx, bz) in ((x - 0.5, z, x + 0.5, z), (x, z - 0.5, x, z + 0.5)):
                y0, y1 = cy - 6, cy + 8
                quad = [(ax, y1, az), (ax, y0, az), (bx, y0, bz), (bx, y1, bz)]
                vs = [v0, v0 + s]
                uvq = [(u0, vs[0]), (u0, vs[1]), (u0 + s, vs[1]), (u0 + s, vs[0])]
                for i in (0, 1, 2, 0, 2, 3):
                    pos.append(quad[i]); nrm.append((0, 1, 0)); col.append((1, 1, 1, 1)); uv.append(uvq[i])
                    lm.append((0, 240)); mid.append((u0 + s / 2, v0 + s / 2)); ent.append((0, 0, 0, 0))
                    tan.append((1, 0, 0, 1))
    f = lambda a: np.array(a, np.float32)  # noqa: E731
    return {"pos": f(pos), "normal": f(nrm), "color": f(col), "uv": f(uv), "lm": f(lm), "mid": f(mid),
            "ent": f(ent), "tangent": f(tan)}
