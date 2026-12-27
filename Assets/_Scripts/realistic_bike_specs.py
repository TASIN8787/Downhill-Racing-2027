"""Authoritative realistic pro downhill race bike specifications for Downhill Racing 2027 (BIKE-001..BIKE-006).

Every hex color, finish, anodized coil spring, fork lower colorway, lock-ring color, linkage finish,
rim decal scheme, and frame branding matches the reference sheets in `Assets/Bike sheets/`.
"""

from __future__ import annotations
from typing import Dict, Any


def hex_to_lin(h: str) -> tuple[float, float, float]:
    h = h.lstrip("#")
    vals = [int(h[i : i + 2], 16) / 255.0 for i in (0, 2, 4)]
    return tuple((c / 12.92) if c <= 0.04045 else (((c + 0.055) / 1.055) ** 2.4) for c in vals)


def hex_to_rgb255(h: str) -> tuple[int, int, int]:
    h = h.lstrip("#")
    return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16))


REALISTIC_BIKE_SPECS: Dict[str, Dict[str, Any]] = {
    "BIKE-001": {
        "id": "BIKE-001",
        "slug": "BIKE-001_pessi_penlassino",
        "rider_id": "CHAR-001",
        "rider_name": "Pessi Penlassino",
        "country": "Argentina",
        "country_code": "ARG 01",
        "brand_text": "PENLASSINO",
        "frame_finish": "gloss",          # Gloss Finish Carbon Fiber
        "rear_same_as_frame": True,       # White rear stays with sky blue stripes
        "fork_lower_style": "dark_decal", # Matte Black lowers with Sky Blue decals
        "rocker_finish": "matte_carbon",
        "livery_style": "arg_stripes",
        "colors": {
            "frame_hex": "#F4F6F8",
            "accent_hex": "#4DA8DA",
            "accent2_hex": "#17191B",
            "rear_hex": "#F4F6F8",
            "fork_lower_hex": "#17191B",
            "fork_decal_hex": "#4DA8DA",
            "fork_decal2_hex": "#F4F6F8",
            "coil_hex": "#4DA8DA",
            "dial_hex": "#4DA8DA",
            "lockring_hex": "#4DA8DA",
            "rim_decal_hex": "#4DA8DA",
            "rim_decal2_hex": "#E5E9EC",
            "saddle_stripe_hex": "#4DA8DA",
            "text_hex": "#17191B",
            "code_hex": "#4DA8DA",
        },
    },
    "BIKE-002": {
        "id": "BIKE-002",
        "slug": "BIKE-002_shahi_padnan",
        "rider_id": "CHAR-002",
        "rider_name": "Shahi Padnan",
        "country": "Bangladesh",
        "country_code": "BGD 02",
        "brand_text": "PADNAN",
        "frame_finish": "satin",          # Deep Satin Green Carbon
        "rear_same_as_frame": False,      # Matte Raw Carbon rear triangle
        "fork_lower_style": "dark_decal", # Matte Black lowers with Green/Red decals
        "rocker_finish": "matte_carbon",
        "livery_style": "bgd_slash",
        "colors": {
            "frame_hex": "#0B7A42",
            "accent_hex": "#D92732",
            "accent2_hex": "#17191B",
            "rear_hex": "#17191B",
            "fork_lower_hex": "#17191B",
            "fork_decal_hex": "#0B7A42",
            "fork_decal2_hex": "#D92732",
            "coil_hex": "#D92732",
            "dial_hex": "#D92732",
            "lockring_hex": "#D92732",
            "rim_decal_hex": "#D92732",
            "rim_decal2_hex": "#0B7A42",
            "saddle_stripe_hex": "#D92732",
            "text_hex": "#D92732",
            "code_hex": "#D92732",
        },
    },
    "BIKE-003": {
        "id": "BIKE-003",
        "slug": "BIKE-003_tassi_junior",
        "rider_id": "CHAR-003",
        "rider_name": "Tassi Junior",
        "country": "Brazil",
        "country_code": "BRA 03",
        "brand_text": "TASSI JR",
        "frame_finish": "gloss",          # Deep Gloss Blue Carbon
        "rear_same_as_frame": False,      # Matte Raw Carbon rear triangle w/ yellow+blue stripes
        "fork_lower_style": "painted",    # Deep Gloss Blue lowers w/ yellow decals
        "rocker_finish": "matte_carbon",
        "livery_style": "bra_chevron",
        "colors": {
            "frame_hex": "#0D47A1",
            "accent_hex": "#F7C600",
            "accent2_hex": "#17191B",
            "rear_hex": "#17191B",
            "fork_lower_hex": "#0D47A1",
            "fork_decal_hex": "#F7C600",
            "fork_decal2_hex": "#F4F6F8",
            "coil_hex": "#F7C600",
            "dial_hex": "#F7C600",
            "lockring_hex": "#F7C600",
            "rim_decal_hex": "#F7C600",
            "rim_decal2_hex": "#0D47A1",
            "saddle_stripe_hex": "#F7C600",
            "text_hex": "#F4F6F8",
            "code_hex": "#F7C600",
        },
    },
    "BIKE-004": {
        "id": "BIKE-004",
        "slug": "BIKE-004_samira_samiri",
        "rider_id": "CHAR-004",
        "rider_name": "Samira Samiri",
        "country": "India",
        "country_code": "IND 04",
        "brand_text": "SAMIRI",
        "frame_finish": "gloss",          # Gloss Pearl White Carbon
        "rear_same_as_frame": True,       # Gloss Pearl White rear stays w/ saffron & emerald stripes
        "fork_lower_style": "painted",    # Gloss Pearl White lowers w/ orange & green stripes
        "rocker_finish": "matte_carbon",
        "livery_style": "ind_sweep",
        "colors": {
            "frame_hex": "#F4F6F8",
            "accent_hex": "#F26D21",
            "accent2_hex": "#138808",
            "rear_hex": "#F4F6F8",
            "fork_lower_hex": "#F4F6F8",
            "fork_decal_hex": "#F26D21",
            "fork_decal2_hex": "#138808",
            "coil_hex": "#F26D21",
            "dial_hex": "#4DA8DA",
            "lockring_hex": "#33363A",
            "rim_decal_hex": "#F26D21",
            "rim_decal2_hex": "#138808",
            "saddle_stripe_hex": "#F26D21",
            "text_hex": "#F26D21",
            "code_hex": "#138808",
        },
    },
    "BIKE-005": {
        "id": "BIKE-005",
        "slug": "BIKE-005_anito_papareo",
        "rider_id": "CHAR-005",
        "rider_name": "Anito Papareo",
        "country": "Italy",
        "country_code": "ITA 05",
        "brand_text": "PAPAREO",
        "frame_finish": "matte_carbon",   # Matte Raw Carbon / Stealth Black
        "rear_same_as_frame": True,       # Stealth Black rear stays w/ white+green pinstripes
        "fork_lower_style": "dark_decal", # Matte Black lowers w/ white+green decals
        "rocker_finish": "cnc_silver",    # Signature CNC Silver Linkage Rocker!
        "livery_style": "ita_pinstripe",
        "colors": {
            "frame_hex": "#17191B",
            "accent_hex": "#F4F6F8",
            "accent2_hex": "#008C45",
            "rear_hex": "#17191B",
            "fork_lower_hex": "#17191B",
            "fork_decal_hex": "#F4F6F8",
            "fork_decal2_hex": "#008C45",
            "coil_hex": "#1C1F24",        # Matte Black Coil Spring!
            "dial_hex": "#008C45",        # Green Anodized Dials!
            "lockring_hex": "#2A2E33",
            "rim_decal_hex": "#F4F6F8",
            "rim_decal2_hex": "#008C45",
            "saddle_stripe_hex": "#008C45",
            "text_hex": "#F4F6F8",
            "code_hex": "#008C45",
        },
    },
    "BIKE-006": {
        "id": "BIKE-006",
        "slug": "BIKE-006_rijlo_puff",
        "rider_id": "CHAR-006",
        "rider_name": "Rijlo Puff",
        "country": "England",
        "country_code": "ENG 06",
        "brand_text": "RIJLO",
        "frame_finish": "gloss",          # High-Gloss White Carbon
        "rear_same_as_frame": True,       # Gloss White rear stays w/ crimson geometric bands
        "fork_lower_style": "painted",    # Signature Crimson Red lower fork!
        "rocker_finish": "matte_carbon",
        "livery_style": "eng_crosscut",
        "colors": {
            "frame_hex": "#F4F6F8",
            "accent_hex": "#C8102E",
            "accent2_hex": "#17191B",
            "rear_hex": "#F4F6F8",
            "fork_lower_hex": "#C8102E",
            "fork_decal_hex": "#F4F6F8",
            "fork_decal2_hex": "#17191B",
            "coil_hex": "#C8102E",
            "dial_hex": "#E2E6E8",        # Silver adjustment dials!
            "lockring_hex": "#C8102E",
            "rim_decal_hex": "#C8102E",
            "rim_decal2_hex": "#F4F6F8",
            "saddle_stripe_hex": "#C8102E",
            "text_hex": "#C8102E",
            "code_hex": "#17191B",
        },
    },
}
