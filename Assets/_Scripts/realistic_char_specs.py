"""Authoritative realistic MPFB2 + CC0 character specifications for all 6 Downhill Racing 2027 racers."""

from __future__ import annotations
from typing import Dict, Any


REALISTIC_CHAR_SPECS: Dict[str, Dict[str, Any]] = {
    "CHAR-001": {
        "id": "CHAR-001",
        "slug": "CHAR-001_pessi_penlassino",
        "name": "Pessi Penlassino",
        "country": "Argentina",
        "gender": "female",
        "target_height_m": 1.72,
        "has_braid": True,
        "livery": "pessi_arg",
        "mpfb_macro": {
            "gender": 0.0, "age": 0.50, "muscle": 0.62, "weight": 0.44,
            "proportions": 0.55, "height": 0.58, "cupsize": 0.44, "firmness": 0.72,
            "caucasian": 0.70, "asian": 0.20, "african": 0.10,
        },
        "cc0_skin": "Callharvey3d midtoned female",
        "skin_tint": (0.96, 0.90, 0.85),
        "eye_tint": (0.45, 0.30, 0.20),
        "cc0_eyebrow": "Eyebrow003",
        "cc0_hair": "Elvs french braid variation",
        "hair_tint": (0.28, 0.17, 0.11),
        "colors": {
            "jersey_base": (0.86, 0.88, 0.90),
            "jersey_accent": (0.16, 0.56, 0.82),
            "jersey_dark": (0.008, 0.009, 0.011),
            "trouser_base": (0.008, 0.009, 0.011),
            "trouser_accent1": (0.16, 0.56, 0.82),
            "trouser_accent2": (0.86, 0.88, 0.90),
            "helmet_base": (0.91, 0.92, 0.93),
            "helmet_stripe1": (0.16, 0.56, 0.82),
            "helmet_stripe2": (0.82, 0.58, 0.14),
            "goggle_frame": (0.16, 0.56, 0.82),
            "lens_tint": (0.03, 0.06, 0.09),
            "armor_upper": (0.022, 0.025, 0.029),
            "armor_knee": (0.022, 0.025, 0.029),
            "glove": (0.018, 0.020, 0.024),
            "shoe_tint_rgb": (48, 52, 58),
            "accent_hex": "#74C8EA",
        },
    },
    "CHAR-002": {
        "id": "CHAR-002",
        "slug": "CHAR-002_shahi_padnan",
        "name": "Shahi Padnan",
        "country": "Bangladesh",
        "gender": "male",
        "target_height_m": 1.78,
        "has_braid": False,
        "livery": "shahi_bgd",
        "mpfb_macro": {
            "gender": 1.0, "age": 0.50, "muscle": 0.70, "weight": 0.48,
            "proportions": 0.56, "height": 0.53,
            "caucasian": 0.35, "asian": 0.55, "african": 0.10,
        },
        "cc0_skin": "Young asian male",
        "skin_tint": (0.68, 0.48, 0.36),
        "eye_tint": (0.28, 0.18, 0.12),
        "cc0_eyebrow": "Eyebrow006",
        "cc0_hair": "Short02",
        "hair_tint": (0.08, 0.08, 0.08),
        "colors": {
            "jersey_base": (0.012, 0.21, 0.075),     # Deep Green #0B7A42 linear
            "jersey_accent": (0.68, 0.032, 0.045),   # Crimson Red #D92732 linear
            "jersey_dark": (0.008, 0.009, 0.011),
            "trouser_base": (0.008, 0.009, 0.011),
            "trouser_accent1": (0.012, 0.21, 0.075),
            "trouser_accent2": (0.68, 0.032, 0.045),
            "helmet_base": (0.012, 0.21, 0.075),
            "helmet_stripe1": (0.68, 0.032, 0.045),
            "helmet_stripe2": (0.015, 0.017, 0.020),
            "goggle_frame": (0.016, 0.018, 0.020),
            "lens_tint": (0.04, 0.05, 0.045),
            "armor_upper": (0.020, 0.022, 0.026),
            "armor_knee": (0.020, 0.022, 0.026),
            "glove": (0.016, 0.018, 0.020),
            "shoe_tint_rgb": (34, 38, 42),
            "accent_hex": "#D92732",
        },
    },
    "CHAR-003": {
        "id": "CHAR-003",
        "slug": "CHAR-003_tassi_junior",
        "name": "Tassi Junior",
        "country": "Brazil",
        "gender": "male",
        "target_height_m": 1.78,
        "has_braid": False,
        "livery": "tassi_bra",
        "mpfb_macro": {
            "gender": 1.0, "age": 0.48, "muscle": 0.72, "weight": 0.48,
            "proportions": 0.56, "height": 0.53,
            "caucasian": 0.48, "asian": 0.22, "african": 0.30,
        },
        "cc0_skin": "Toigo light skin male bronze",
        "skin_tint": (0.76, 0.56, 0.42),
        "eye_tint": (0.32, 0.20, 0.13),
        "cc0_eyebrow": "Eyebrow007",
        "cc0_hair": "Short03",
        "hair_tint": (0.11, 0.09, 0.07),
        "colors": {
            "jersey_base": (0.018, 0.145, 0.48),     # Electric Blue #1467B8
            "jersey_accent": (0.88, 0.54, 0.045),    # Solar Yellow #F2C230
            "jersey_dark": (0.008, 0.009, 0.010),
            "trouser_base": (0.008, 0.009, 0.010),
            "trouser_accent1": (0.018, 0.145, 0.48),
            "trouser_accent2": (0.88, 0.54, 0.045),
            "helmet_base": (0.018, 0.145, 0.48),
            "helmet_stripe1": (0.88, 0.54, 0.045),
            "helmet_stripe2": (0.86, 0.88, 0.90),
            "goggle_frame": (0.018, 0.032, 0.055),
            "lens_tint": (0.03, 0.05, 0.09),
            "armor_upper": (0.020, 0.023, 0.026),
            "armor_knee": (0.020, 0.023, 0.026),
            "glove": (0.016, 0.018, 0.020),
            "shoe_tint_rgb": (36, 40, 44),
            "accent_hex": "#F2C230",
        },
    },
    "CHAR-004": {
        "id": "CHAR-004",
        "slug": "CHAR-004_samira_samiri",
        "name": "Samira Samiri",
        "country": "India",
        "gender": "female",
        "target_height_m": 1.70,
        "has_braid": True,
        "livery": "samira_ind",
        "mpfb_macro": {
            "gender": 0.0, "age": 0.49, "muscle": 0.60, "weight": 0.43,
            "proportions": 0.55, "height": 0.575, "cupsize": 0.44, "firmness": 0.72,
            "caucasian": 0.35, "asian": 0.55, "african": 0.10,
        },
        "cc0_skin": "Cutoff3d indian female enhanced",
        "skin_tint": (0.92, 0.85, 0.80),
        "eye_tint": (0.26, 0.16, 0.11),
        "cc0_eyebrow": "Eyebrow003",
        "cc0_hair": "Elvs french braid variation",
        "hair_tint": (0.09, 0.08, 0.07),
        "colors": {
            "jersey_base": (0.88, 0.85, 0.79),       # Off-White #F4F1E9
            "jersey_accent": (0.86, 0.18, 0.022),    # Energetic Orange #EF7622
            "jersey_accent2": (0.015, 0.22, 0.075),  # Forest Green #16824A
            "jersey_dark": (0.014, 0.016, 0.019),
            "trouser_base": (0.86, 0.84, 0.78),      # Off-White DH Trousers
            "trouser_accent1": (0.86, 0.18, 0.022),  # Orange outer stripes
            "trouser_accent2": (0.015, 0.22, 0.075), # Forest Green panels
            "helmet_base": (0.89, 0.87, 0.82),
            "helmet_stripe1": (0.86, 0.18, 0.022),
            "helmet_stripe2": (0.015, 0.22, 0.075),
            "goggle_frame": (0.015, 0.22, 0.075),
            "lens_tint": (0.07, 0.05, 0.03),
            "armor_upper": (0.024, 0.028, 0.032),
            "armor_knee": (0.84, 0.81, 0.76),        # Off-White sculpted knee pads!
            "glove": (0.022, 0.025, 0.029),
            "shoe_tint_rgb": (215, 210, 198),        # Off-white DH sneakers!
            "accent_hex": "#EF7622",
        },
    },
    "CHAR-005": {
        "id": "CHAR-005",
        "slug": "CHAR-005_anito_papareo",
        "name": "Anito Papareo",
        "country": "Italy",
        "gender": "male",
        "target_height_m": 1.79,
        "has_braid": False,
        "livery": "anito_ita",
        "mpfb_macro": {
            "gender": 1.0, "age": 0.52, "muscle": 0.68, "weight": 0.46,
            "proportions": 0.56, "height": 0.54,
            "caucasian": 0.85, "asian": 0.10, "african": 0.05,
        },
        "cc0_skin": "Toigo light skin male bronze",
        "skin_tint": (0.88, 0.74, 0.62),
        "eye_tint": (0.38, 0.25, 0.17),
        "cc0_eyebrow": "Eyebrow005",
        "cc0_hair": "Cortu short messy hair",
        "hair_tint": (0.14, 0.11, 0.09),
        "colors": {
            "jersey_base": (0.008, 0.009, 0.011),    # Stealth Matte Black
            "jersey_accent": (0.86, 0.86, 0.82),     # Off-White side pillars
            "jersey_accent2": (0.010, 0.20, 0.068),  # Italian Racing Green #087C45
            "jersey_dark": (0.007, 0.008, 0.010),
            "trouser_base": (0.008, 0.009, 0.011),
            "trouser_accent1": (0.86, 0.86, 0.82),
            "trouser_accent2": (0.010, 0.20, 0.068),
            "helmet_base": (0.012, 0.014, 0.016),    # Stealth Gloss Black helmet
            "helmet_stripe1": (0.86, 0.86, 0.82),
            "helmet_stripe2": (0.010, 0.20, 0.068),
            "goggle_frame": (0.015, 0.017, 0.019),
            "lens_tint": (0.03, 0.05, 0.04),
            "armor_upper": (0.020, 0.023, 0.026),
            "armor_knee": (0.020, 0.023, 0.026),
            "glove": (0.014, 0.016, 0.018),
            "shoe_tint_rgb": (32, 36, 40),
            "accent_hex": "#087C45",
        },
    },
    "CHAR-006": {
        "id": "CHAR-006",
        "slug": "CHAR-006_rijlo_puff",
        "name": "Rijlo Puff",
        "country": "England",
        "gender": "male",
        "target_height_m": 1.80,
        "has_braid": False,
        "livery": "rijlo_eng",
        "mpfb_macro": {
            "gender": 1.0, "age": 0.50, "muscle": 0.72, "weight": 0.50,
            "proportions": 0.56, "height": 0.548,
            "caucasian": 0.95, "asian": 0.05, "african": 0.00,
        },
        "cc0_skin": "Young caucasian male",
        "skin_tint": (0.94, 0.86, 0.78),
        "eye_tint": (0.26, 0.42, 0.54),              # Cool English blue-grey eyes!
        "cc0_eyebrow": "Eyebrow005",
        "cc0_hair": "Short01",
        "hair_tint": (0.45, 0.31, 0.20),
        "colors": {
            "jersey_base": (0.88, 0.88, 0.84),       # Technical Pure White #F3F3EE
            "jersey_accent": (0.58, 0.028, 0.036),   # England Racing Red #C9272C
            "jersey_dark": (0.018, 0.020, 0.022),
            "trouser_base": (0.88, 0.88, 0.84),      # Pure White DH Trousers
            "trouser_accent1": (0.58, 0.028, 0.036), # Bold Racing Red panels
            "trouser_accent2": (0.022, 0.024, 0.027),
            "helmet_base": (0.90, 0.90, 0.86),
            "helmet_stripe1": (0.58, 0.028, 0.036),
            "helmet_stripe2": (0.018, 0.020, 0.022),
            "goggle_frame": (0.58, 0.028, 0.036),    # Racing Red goggles!
            "lens_tint": (0.06, 0.04, 0.04),
            "armor_upper": (0.84, 0.84, 0.80),       # Pure White shoulder armor!
            "armor_knee": (0.86, 0.86, 0.82),        # Pure White knee armor!
            "glove": (0.80, 0.80, 0.78),             # White leather DH gloves!
            "shoe_tint_rgb": (222, 220, 214),        # Pure White DH sneakers!
            "accent_hex": "#C9272C",
        },
    },
}
