"""
Whoop Fitness Tracker for Tidbyt
Displays Recovery, Sleep, and Strain rings with key metrics.
"""

load("render.star", "render")
load("http.star", "http")
load("math.star", "math")
load("schema.star", "schema")
load("encoding/json.star", "json")
load("cache.star", "cache")

WHOOP_API_BASE = "https://api.prod.whoop.com/developer"

# Ring dimensions
RING_OUTER = 11
RING_INNER = 7
RING_CX = 5
RING_CY = 5

# Colors for each metric
COLOR_RECOVERY_GREEN = "#00E676"
COLOR_RECOVERY_YELLOW = "#FFD600"
COLOR_RECOVERY_RED = "#FF1744"
COLOR_SLEEP = "#448AFF"
COLOR_STRAIN = "#FF9100"
COLOR_BG_RING = "#222222"
COLOR_BG = "#000000"
COLOR_TEXT = "#FFFFFF"
COLOR_TEXT_DIM = "#888888"

def main(config):
    token = config.get("auth_token") or ""

    if token == "":
        return render_demo()

    # Fetch data from Whoop API
    recovery_data = fetch_recovery(token)
    sleep_data = fetch_sleep(token)
    strain_data = fetch_strain(token)

    return render_widget(recovery_data, sleep_data, strain_data)

def fetch_recovery(token):
    cache_key = "whoop_recovery"
    cached = cache.get(cache_key)
    if cached:
        return json.decode(cached)

    resp = http.get(
        WHOOP_API_BASE + "/v2/recovery",
        headers = {"Authorization": "Bearer " + token},
        params = {"limit": "1"},
    )
    if resp.status_code != 200:
        return None

    records = resp.json().get("records", [])
    if len(records) == 0:
        return None

    rec = records[0]
    if rec.get("score_state") != "SCORED":
        return None

    score = rec.get("score", {})
    data = {
        "recovery_score": score.get("recovery_score", 0),
        "hrv": score.get("hrv_rmssd_milli", 0),
        "rhr": score.get("resting_heart_rate", 0),
    }
    cache.set(cache_key, json.encode(data), ttl_seconds = 300)
    return data

def fetch_sleep(token):
    cache_key = "whoop_sleep"
    cached = cache.get(cache_key)
    if cached:
        return json.decode(cached)

    resp = http.get(
        WHOOP_API_BASE + "/v2/activity/sleep",
        headers = {"Authorization": "Bearer " + token},
        params = {"limit": "1"},
    )
    if resp.status_code != 200:
        return None

    records = resp.json().get("records", [])
    if len(records) == 0:
        return None

    rec = records[0]
    if rec.get("score_state") != "SCORED" or rec.get("nap", False):
        return None

    score = rec.get("score", {})
    perf = score.get("sleep_performance_percentage", 0)
    stage = score.get("stage_summary", {})
    total_sleep_ms = (
        stage.get("total_light_sleep_time_milli", 0) +
        stage.get("total_slow_wave_sleep_time_milli", 0) +
        stage.get("total_rem_sleep_time_milli", 0)
    )
    hours = total_sleep_ms // 3600000
    mins = (total_sleep_ms % 3600000) // 60000

    data = {
        "sleep_performance": int(perf),
        "hours": int(hours),
        "mins": int(mins),
    }
    cache.set(cache_key, json.encode(data), ttl_seconds = 300)
    return data

def fetch_strain(token):
    cache_key = "whoop_strain"
    cached = cache.get(cache_key)
    if cached:
        return json.decode(cached)

    resp = http.get(
        WHOOP_API_BASE + "/v2/cycle",
        headers = {"Authorization": "Bearer " + token},
        params = {"limit": "1"},
    )
    if resp.status_code != 200:
        return None

    records = resp.json().get("records", [])
    if len(records) == 0:
        return None

    rec = records[0]
    if rec.get("score_state") != "SCORED":
        return None

    score = rec.get("score", {})
    strain_val = score.get("strain", 0)
    cal_kj = score.get("kilojoule", 0)
    cal_kcal = int(cal_kj * 0.239006)

    data = {
        "strain": strain_val,
        "strain_pct": min(int(strain_val / 21.0 * 100), 100),
        "calories": cal_kcal,
    }
    cache.set(cache_key, json.encode(data), ttl_seconds = 300)
    return data

def format_strain(val):
    """Format strain value like 12.4 since Starlark has no %.1f."""
    whole = int(val)
    frac = int((val - whole) * 10 + 0.5)
    if frac >= 10:
        whole = whole + 1
        frac = 0
    return "%d.%d" % (whole, frac)

def render_widget(recovery_data, sleep_data, strain_data):
    # Extract values with fallbacks
    recovery_score = recovery_data["recovery_score"] if recovery_data else 0
    recovery_hrv = recovery_data["hrv"] if recovery_data else 0
    sleep_perf = sleep_data["sleep_performance"] if sleep_data else 0
    sleep_h = sleep_data["hours"] if sleep_data else 0
    sleep_m = sleep_data["mins"] if sleep_data else 0
    strain_pct = strain_data["strain_pct"] if strain_data else 0
    strain_val = strain_data["strain"] if strain_data else 0

    # Choose recovery color based on score
    recovery_color = COLOR_RECOVERY_RED
    if recovery_score >= 67:
        recovery_color = COLOR_RECOVERY_GREEN
    elif recovery_score >= 34:
        recovery_color = COLOR_RECOVERY_YELLOW

    return render.Root(
        delay = 75,
        child = render.Column(
            children = [
                # Top row: 3 rings with labels
                render.Row(
                    expanded = True,
                    main_align = "space_evenly",
                    cross_align = "center",
                    children = [
                        render_ring_block(recovery_score, 100, recovery_color, "R"),
                        render_ring_block(sleep_perf, 100, COLOR_SLEEP, "S"),
                        render_ring_block(strain_pct, 100, COLOR_STRAIN, "D"),
                    ],
                ),
                render.Box(height = 1),
                # Bottom section: scrolling stats
                render.Marquee(
                    width = 64,
                    offset_start = 64,
                    child = render.Row(
                        children = [
                            render_stat_pill(recovery_color, "%d%%" % recovery_score, "Recovery"),
                            render.Box(width = 6),
                            render_stat_pill(COLOR_SLEEP, "%dh%dm" % (sleep_h, sleep_m), "Sleep"),
                            render.Box(width = 6),
                            render_stat_pill(COLOR_STRAIN, format_strain(strain_val), "Strain"),
                            render.Box(width = 6),
                            render_stat_pill(COLOR_TEXT_DIM, "%d" % int(recovery_hrv), "HRV"),
                        ],
                    ),
                ),
            ],
        ),
    )

def render_ring_block(value, max_val, color, label):
    """Render a ring with a percentage fill and a label below."""
    pct = value / max_val if max_val > 0 else 0
    if pct > 1:
        pct = 1

    ring_pixels = build_ring_pixels(pct, color)

    return render.Column(
        cross_align = "center",
        children = [
            render.Stack(
                children = [
                    # Background ring
                    render.Stack(children = build_ring_pixels(1.0, COLOR_BG_RING)),
                    # Filled ring
                    render.Stack(children = ring_pixels),
                    # Center value
                    render.Box(
                        width = RING_OUTER,
                        height = RING_OUTER,
                        child = render.Text(
                            content = "%d" % value,
                            font = "CG-pixel-3x5-mono",
                            color = color,
                        ),
                    ),
                ],
            ),
            render.Text(
                content = label,
                font = "CG-pixel-3x5-mono",
                color = COLOR_TEXT_DIM,
            ),
        ],
    )

def build_ring_pixels(fill_pct, color):
    """Build a circular ring as a series of pixel boxes.

    We define the ring as pixels on an 11x11 grid that are part of
    a circle outline (between inner radius 3 and outer radius 5.5).
    Pixels are ordered clockwise from the top (12 o'clock) so that
    fill_pct draws from the top going clockwise.
    """
    # Pre-computed ring pixel coordinates sorted clockwise from top-center.
    # Generated from a circle with outer_r=5.5 and inner_r=3 on an 11x11 grid.
    ring_coords = [
        # top
        (4, 0), (5, 0), (6, 0),
        # top-right
        (7, 0), (7, 1), (8, 1), (8, 2), (9, 2), (9, 3),
        # right
        (10, 3), (10, 4), (10, 5), (10, 6), (10, 7),
        # bottom-right
        (9, 7), (9, 8), (8, 8), (8, 9), (7, 9), (7, 10),
        # bottom
        (6, 10), (5, 10), (4, 10),
        # bottom-left
        (3, 10), (3, 9), (2, 9), (2, 8), (1, 8), (1, 7),
        # left
        (0, 7), (0, 6), (0, 5), (0, 4), (0, 3),
        # top-left
        (1, 3), (1, 2), (2, 2), (2, 1), (3, 1), (3, 0),
    ]

    total = len(ring_coords)
    num_filled = int(total * fill_pct)
    pixels = []
    for i in range(num_filled):
        x, y = ring_coords[i][0], ring_coords[i][1]
        pixels.append(
            render.Padding(
                pad = (x, y, 0, 0),
                child = render.Box(width = 1, height = 1, color = color),
            ),
        )
    return pixels

def render_stat_pill(color, value_str, label_str):
    """Render a small stat display: colored value with label."""
    return render.Row(
        cross_align = "center",
        children = [
            render.Text(content = value_str, font = "CG-pixel-3x5-mono", color = color),
            render.Box(width = 1),
            render.Text(content = label_str, font = "CG-pixel-3x5-mono", color = COLOR_TEXT_DIM),
        ],
    )

def render_demo():
    """Render a demo with sample data when no auth token is configured."""
    return render_widget(
        {"recovery_score": 72, "hrv": 45, "rhr": 58},
        {"sleep_performance": 85, "hours": 7, "mins": 23},
        {"strain": 12.4, "strain_pct": 59, "calories": 2150},
    )

def get_schema():
    return schema.Schema(
        version = "1",
        fields = [
            schema.Text(
                id = "auth_token",
                name = "Whoop API Token",
                desc = "Your Whoop OAuth access token. Get one from developer.whoop.com",
                icon = "key",
            ),
        ],
    )
