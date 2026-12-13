"""Draw draft mockups of the three Power BI pages from the real marts.

The images are a target for building the report, not screenshots of it.
Each one is drawn at Power BI's 1280 x 720 canvas size, uses the same
layout, field choices and theme colours as powerbi/BUILD_GUIDE.md, and
computes every number with SQL on the marts (no typed-in values). A band
below the canvas says it is a matplotlib mockup.

Run from the project root, with Postgres running:
    .venv\\Scripts\\python scripts\\render_dashboard_mockups.py
"""
from __future__ import annotations

import datetime as dt
import logging
import sys
from collections.abc import Callable, Sequence
from decimal import Decimal
from pathlib import Path

import matplotlib

matplotlib.use("Agg")
import matplotlib.dates as mdates  # noqa: E402
import matplotlib.pyplot as plt  # noqa: E402
import psycopg  # noqa: E402
from matplotlib.axes import Axes  # noqa: E402
from matplotlib.figure import Figure  # noqa: E402
from matplotlib.patches import FancyBboxPatch, Rectangle  # noqa: E402
from matplotlib.ticker import FuncFormatter  # noqa: E402

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
from ingestion.config import PROJECT_ROOT, db_conninfo, setup_logging  # noqa: E402

log = logging.getLogger("render_dashboard_mockups")

OUT_DIR = PROJECT_ROOT / "docs" / "mockups"

# Canvas in pixels; the figure is 100 dpi, so 1 inch = 100 px.
CANVAS_W, CANVAS_H, FOOTER_H = 1280, 720, 28
DPI = 100

# Theme colours (powerbi/theme.json).
BLUE, ORANGE = "#257de0", "#f47230"
INK, MUTED, GRID, BASELINE = "#191919", "#666666", "#e7e7e7", "#c2c2c2"
PAGE, SURFACE = "#f9f9f9", "#ffffff"
RED, MID = "#ec4647", "#efefef"

plt.rcParams["font.family"] = ["Segoe UI", "DejaVu Sans"]

Row = tuple


def fetch(conn: psycopg.Connection, sql: str) -> list[Row]:
    """Run one query; numeric (Decimal) values come back as float for plotting."""
    rows = conn.execute(sql).fetchall()
    return [tuple(float(v) if isinstance(v, Decimal) else v for v in row) for row in rows]


def pt(px: float) -> float:
    """Font size in points for a size in pixels at 100 dpi."""
    return px * 72 / DPI


def new_page() -> Figure:
    """A figure the size of the canvas plus a footer band."""
    fig = plt.figure(figsize=(CANVAS_W / DPI, (CANVAS_H + FOOTER_H) / DPI), dpi=DPI)
    fig.patch.set_facecolor(PAGE)
    return fig


def frac(x: float, y: float, w: float = 0, h: float = 0) -> tuple[float, float, float, float]:
    """Pixel box measured from the canvas top-left -> figure fractions."""
    total_h = CANVAS_H + FOOTER_H
    return (x / CANVAS_W, 1 - (y + h) / total_h, w / CANVAS_W, h / total_h)


def text(fig: Figure, x: float, y: float, s: str, size: float, color: str = INK,
         weight: str = "normal", ha: str = "left", va: str = "top") -> None:
    """Place text at a pixel position."""
    fx, fy, _, _ = frac(x, y)
    fig.text(fx, fy, s, fontsize=pt(size), color=color, weight=weight, ha=ha, va=va)


def panel(fig: Figure, x: float, y: float, w: float, h: float, title: str | None = None) -> None:
    """White visual container with an optional title, like a Power BI visual."""
    fx, fy, fw, fh = frac(x, y, w, h)
    fig.patches.append(FancyBboxPatch(
        (fx, fy), fw, fh, boxstyle="round,pad=0,rounding_size=0.004",
        transform=fig.transFigure, facecolor=SURFACE, edgecolor="#e2e2e2", linewidth=0.8,
        zorder=-2))
    if title:
        text(fig, x + 12, y + 10, title, 13, weight="semibold")


def page_header(fig: Figure, title: str, subtitle: str) -> None:
    text(fig, 24, 16, title, 20, weight="semibold")
    text(fig, 24, 46, subtitle, 11.5, color=MUTED)


def footer(fig: Figure, page_name: str) -> None:
    fx, fy, fw, fh = frac(0, CANVAS_H, CANVAS_W, FOOTER_H)
    fig.patches.append(Rectangle((fx, fy), fw, fh, transform=fig.transFigure,
                                 facecolor="#fff4d6", edgecolor="none", zorder=-1))
    text(fig, 24, CANVAS_H + 7,
         f"DRAFT MOCKUP ({page_name}): drawn with matplotlib from the project's dbt marts by "
         "scripts/render_dashboard_mockups.py. Not a Power BI screenshot.",
         11, color="#5c4400")


def slicer(fig: Figure, x: float, y: float, w: float, header: str, value: str) -> None:
    """A dropdown or between-style slicer: header text above a box."""
    text(fig, x, y, header, 11, color=MUTED)
    fx, fy, fw, fh = frac(x, y + 18, w, 28)
    fig.patches.append(Rectangle((fx, fy), fw, fh, transform=fig.transFigure,
                                 facecolor=SURFACE, edgecolor=BASELINE, linewidth=0.8, zorder=-1))
    text(fig, x + 8, y + 24, value, 12)
    text(fig, x + w - 10, y + 23, "⌄", 13, color=MUTED, ha="right")


def card(fig: Figure, x: float, y: float, w: float, h: float, value: str, label: str) -> None:
    """Card visual: callout value with its category label below."""
    panel(fig, x, y, w, h)
    text(fig, x + w / 2, y + h / 2 - 22, value, 28, weight="semibold", ha="center")
    text(fig, x + w / 2, y + h / 2 + 16, label, 11.5, color=MUTED, ha="center")


def plot_area(fig: Figure, x: float, y: float, w: float, h: float) -> Axes:
    """Axes inside a panel, styled like Power BI: light grid, no frame."""
    ax = fig.add_axes(frac(x, y, w, h))
    ax.set_facecolor(SURFACE)
    for side in ("top", "right", "left", "bottom"):
        ax.spines[side].set_visible(False)
    ax.tick_params(colors=MUTED, labelsize=pt(11), length=0)
    return ax


def pct(v: float, decimals: int = 1) -> str:
    return f"{v * 100:.{decimals}f}%"


def thousands(v: float) -> str:
    return f"{v:,.0f}"


def k_axis(v: float, _pos: int) -> str:
    """Power BI 'Auto' display units on a value axis: 200K, 1M ..."""
    if v == 0:
        return "0K"
    return f"{v / 1e6:g}M" if abs(v) >= 1e6 else f"{v / 1e3:g}K"


def short(s: str, n: int) -> str:
    """Truncate a long category label the way Power BI does."""
    return s if len(s) <= n else s[: n - 1].rstrip() + "…"


def hbar(ax: Axes, labels: Sequence[str], values: Sequence[float],
         fmt: Callable[[float], str], label_chars: int) -> None:
    """Horizontal bars, first item at the top, with data labels."""
    ys = list(range(len(labels)))[::-1]
    ax.barh(ys, values, color=BLUE, height=0.62, zorder=2)
    ax.set_yticks(ys, [short(s, label_chars) for s in labels])
    ax.tick_params(axis="y", labelcolor=INK)
    lo, hi = min(0, min(values)), max(values)
    span = hi - lo
    ax.set_xlim(lo - span * (0.24 if lo < 0 else 0), hi + span * 0.16)
    ax.xaxis.grid(True, color=GRID, linewidth=0.8, zorder=0)
    ax.set_xticklabels([])
    if lo < 0:
        ax.axvline(0, color=BASELINE, linewidth=0.8, zorder=1)
    for yv, v in zip(ys, values):
        ax.text(v + (span * 0.012 if v >= 0 else -span * 0.012), yv, fmt(v),
                va="center", ha="left" if v >= 0 else "right",
                fontsize=pt(11), color=INK, zorder=3)


def lerp_hex(a: str, b: str, t: float) -> str:
    ca = [int(a[i:i + 2], 16) for i in (1, 3, 5)]
    cb = [int(b[i:i + 2], 16) for i in (1, 3, 5)]
    return "#" + "".join(f"{round(x + (y - x) * t):02x}" for x, y in zip(ca, cb))


def diverging(v: float, lo: float, hi: float) -> str:
    """Power BI diverging gradient: minimum red, 0 grey, maximum blue."""
    if v < 0:
        return lerp_hex(MID, RED, v / lo if lo < 0 else 0)
    return lerp_hex(MID, BLUE, v / hi if hi > 0 else 0)


def table(fig: Figure, x: float, y: float, w: float, headers: Sequence[str],
          widths: Sequence[float], rows: Sequence[Sequence[str]],
          right_align: Sequence[bool], fills: dict[tuple[int, int], str] | None = None,
          selected_row: int | None = None, row_h: float = 26) -> None:
    """Power BI table visual: bold header, hairline row separators, no totals."""
    fills = fills or {}
    cx = [x + sum(widths[:i]) for i in range(len(widths))]

    def hline(yy: float, color: str, lw: float) -> None:
        fx, fy, fw, _ = frac(x, yy, w, 0)
        fig.add_artist(plt.Line2D([fx, fx + fw], [fy, fy], transform=fig.transFigure,
                                  color=color, linewidth=lw))

    for i, h in enumerate(headers):
        tx = cx[i] + widths[i] - 8 if right_align[i] else cx[i] + 8
        text(fig, tx, y + 6, h, 11.5, weight="semibold", ha="right" if right_align[i] else "left")
    hline(y + row_h, INK, 0.9)
    for r, row in enumerate(rows):
        ry = y + row_h * (r + 1)
        if selected_row == r:
            fx, fy, fw, fh = frac(x, ry, w, row_h)
            fig.patches.append(Rectangle((fx, fy), fw, fh, transform=fig.transFigure,
                                         facecolor="#e8f1fc", edgecolor="none", zorder=-1))
        for c, val in enumerate(row):
            if (r, c) in fills:
                fx, fy, fw, fh = frac(cx[c] + 2, ry + 2, widths[c] - 4, row_h - 4)
                fig.patches.append(Rectangle((fx, fy), fw, fh, transform=fig.transFigure,
                                             facecolor=fills[(r, c)], edgecolor="none", zorder=-1))
            tx = cx[c] + widths[c] - 8 if right_align[c] else cx[c] + 8
            text(fig, tx, ry + 6, val, 11.5, ha="right" if right_align[c] else "left")
        hline(ry + row_h, GRID, 0.6)


def series_end_label(ax: Axes, x: dt.date, y: float, label: str, color: str) -> None:
    """Series label at the end of a line (Power BI 'Series labels')."""
    ax.annotate(label, (mdates.date2num(x), y), xytext=(6, 0), textcoords="offset points",
                va="center", fontsize=pt(11.5), color=INK, weight="semibold")
    ax.plot([x], [y], marker="o", markersize=5, color=color, zorder=4)


def month_axis(ax: Axes) -> None:
    ax.xaxis.set_major_locator(mdates.MonthLocator(bymonth=(1, 7)))
    ax.xaxis.set_major_formatter(mdates.DateFormatter("%b %Y"))


# --------------------------------------------------------------------------
# Page 1: Trends
# --------------------------------------------------------------------------

def page_trends(conn: psycopg.Connection) -> Figure:
    monthly = fetch(conn, """
        select month_start,
               sum(complaints)                                           as total,
               sum(complaints) filter (where not is_credit_reporting)    as ex_cr
        from marts.mart_monthly_product
        group by month_start
        order by month_start""")
    (complaints, complaints_ly, cr_complaints) = fetch(conn, """
        select sum(complaints) filter (where month_start >= '2026-01-01'),
               sum(complaints) filter (where month_start between '2025-01-01' and '2025-11-01'),
               sum(complaints) filter (where month_start >= '2026-01-01' and is_credit_reporting)
        from marts.mart_monthly_product""")[0]
    (timely, relief) = fetch(conn, """
        select sum(timely_complaints)::numeric / sum(complaints),
               sum(relief_complaints)::numeric / sum(closed_complaints)
        from marts.mart_monthly_product
        where month_start between '2026-01-01' and '2026-11-01' and is_response_mature""")[0]
    yoy_by_product = fetch(conn, """
        select product_group,
               sum(complaints) filter (where month_start >= '2026-01-01')::numeric
                 / sum(complaints) filter (where month_start between '2025-01-01' and '2025-11-01') - 1
        from marts.mart_monthly_product
        where month_start between '2025-01-01' and '2026-11-01'
        group by product_group
        order by 2 desc""")

    fig = new_page()
    page_header(fig, "Consumer complaints: what is growing",
                "CFPB complaints received Jan 2024 to Nov 2026. Timely and relief rates use only "
                "months up to Sep 2026, when most complaints are closed.")
    slicer(fig, 24, 76, 300, "Date received", "1/1/2026  –  30/11/2026")
    slicer(fig, 340, 76, 220, "Product group", "All")

    cards = [
        (thousands(complaints), "Total Complaints"),
        (pct(complaints / complaints_ly - 1), "YoY Growth"),
        (pct(cr_complaints / complaints), "Credit Reporting Share"),
        (pct(timely), "Timely Rate"),
        (pct(relief), "Relief Rate"),
    ]
    cw = (CANVAS_W - 48 - 4 * 12) / 5
    for i, (v, lab) in enumerate(cards):
        card(fig, 24 + i * (cw + 12), 132, cw, 92, v, lab)

    # Line chart: full history (date slicer interaction set to None).
    panel(fig, 24, 236, 760, 460, "Monthly complaints, all months loaded")
    ax = plot_area(fig, 76, 280, 520, 380)
    months = [r[0] for r in monthly]
    ax.plot(months, [r[1] for r in monthly], color=BLUE, linewidth=2, zorder=3)
    ax.plot(months, [r[2] for r in monthly], color=ORANGE, linewidth=2, zorder=3)
    ax.yaxis.grid(True, color=GRID, linewidth=0.8, zorder=0)
    ax.yaxis.set_major_formatter(FuncFormatter(k_axis))
    ax.set_ylim(0, max(r[1] for r in monthly) * 1.08)
    ax.axhline(0, color=BASELINE, linewidth=0.8)
    month_axis(ax)
    series_end_label(ax, months[-1], monthly[-1][1], "Total Complaints", BLUE)
    series_end_label(ax, months[-1], monthly[-1][2], "Complaints ex Credit Reporting", ORANGE)

    # Bar chart: YoY by product group.
    panel(fig, 796, 236, 460, 410, "Change vs same months last year")
    ax = plot_area(fig, 912, 274, 324, 362)
    hbar(ax, [r[0] for r in yoy_by_product], [float(r[1]) for r in yoy_by_product],
         lambda v: pct(v), 18)
    panel(fig, 796, 654, 460, 42)
    text(fig, 808, 660, "Money transfer's fall reflects a January 2025 surge in the base year",
         10.5, color=MUTED)
    text(fig, 808, 676, "(INSIGHTS F2), not fewer problems.", 10.5, color=MUTED)
    footer(fig, "Page 1, Trends")
    return fig


# --------------------------------------------------------------------------
# Page 2: Companies (Student loan selected)
# --------------------------------------------------------------------------

def page_companies(conn: psycopg.Connection) -> Figure:
    product = "Student loan"
    products = [r[0] for r in fetch(conn, "select product_group from marts.dim_product_group order by 1")]
    rows = fetch(conn, f"""
        select company_name, complaints,
               1 - untimely_complaints::numeric / complaints,
               relief_complaints::numeric / nullif(closed_complaints, 0)
        from marts.mart_company_scorecard
        where product_group = '{product}' and is_ranked
        order by complaints desc""")
    (benchmark,) = fetch(conn, f"""
        select sum(relief_complaints)::numeric / sum(closed_complaints)
        from marts.mart_company_scorecard where product_group = '{product}'""")[0]
    untimely = fetch(conn, f"""
        select company_name, untimely_complaints
        from marts.mart_company_scorecard
        where product_group = '{product}'
        order by untimely_complaints desc, company_name
        limit 5""")

    fig = new_page()
    page_header(fig, "How companies respond, by product",
                "12 months to 30 Sep 2026. Companies with at least 100 complaints in the product. "
                "A low relief rate is a prompt to look closer, not proof of poor treatment.")

    # Tile slicer, single select.
    tile_w = (CANVAS_W - 48 - 10 * 4) / 11
    for i, p in enumerate(products):
        tx = 24 + i * (tile_w + 4)
        fx, fy, fw, fh = frac(tx, 76, tile_w, 34)
        sel = p == product
        fig.patches.append(Rectangle((fx, fy), fw, fh, transform=fig.transFigure,
                                     facecolor=BLUE if sel else SURFACE,
                                     edgecolor=BLUE if sel else BASELINE, linewidth=0.8, zorder=-1))
        text(fig, tx + tile_w / 2, 85, p, 11, color="#ffffff" if sel else INK, ha="center",
             weight="semibold" if sel else "normal")

    gaps = [float(r[3]) - float(benchmark) for r in rows]
    lo, hi = min(gaps), max(gaps)
    panel(fig, 24, 124, 780, 572, "Ranked companies in the selected product")
    headers = ["Company", "Complaints", "Timely rate", "Relief rate", "Product relief", "Relief gap"]
    widths = [270, 92, 98, 98, 108, 98]
    body = [[short(r[0], 38), thousands(r[1]), pct(float(r[2])), pct(float(r[3])),
             pct(float(benchmark)), pct(g)] for r, g in zip(rows, gaps)]
    fills = {(i, 5): diverging(g, lo, hi) for i, g in enumerate(gaps)}
    table(fig, 36, 152, sum(widths), headers, widths, body,
          [False, True, True, True, True, True], fills, row_h=34)
    text(fig, 36, 152 + 34 * (len(rows) + 1) + 12,
         "Relief gap = company relief rate minus the product's. Red = below the product, blue = above.",
         10.5, color=MUTED)

    panel(fig, 816, 124, 440, 572, "Complaints not answered in time, top 5")
    ax = plot_area(fig, 1010, 162, 226, 520)
    hbar(ax, [r[0] for r in untimely], [float(r[1]) for r in untimely], thousands, 26)
    footer(fig, "Page 2, Companies")
    return fig


# --------------------------------------------------------------------------
# Page 3: Early warning
# --------------------------------------------------------------------------

def page_early_warning(conn: psycopg.Connection) -> Figure:
    flagged = fetch(conn, """
        select product_group, issue, complaints, trailing_12m_mean, z_score
        from marts.mart_emerging_issues
        where is_emerging and is_latest_month
        order by z_score desc""")
    top_product, top_issue = flagged[0][0], flagged[0][1]
    history = fetch(conn, f"""
        select month_start, complaints,
               case when z_score is not null
                    then trailing_12m_mean + 2 * trailing_12m_sd end as alert_threshold
        from marts.mart_emerging_issues
        where product_group = '{top_product}' and issue = '{top_issue.replace("'", "''")}'
        order by month_start""")
    states = fetch(conn, """
        select state_name, complaints_per_100k_ex_credit_reporting
        from marts.mart_state_rates
        where rank_per_100k_ex_credit_reporting <= 10
        order by rank_per_100k_ex_credit_reporting""")

    fig = new_page()
    page_header(fig, "What to look at next",
                "Issues whose November 2026 count is at least 2 standard deviations above their "
                "previous 12 months, with at least 50 complaints.")

    card(fig, 24, 76, 200, 92, str(len(flagged)), "Flagged Issues Latest Month")
    panel(fig, 236, 76, 536, 92)
    text(fig, 250, 88, "How to read this page", 12, weight="semibold")
    text(fig, 250, 110, "Click an issue in the table: the line chart shows its monthly count and",
         11, color=MUTED)
    text(fig, 250, 128, "the level it had to cross to be flagged (12-month mean + 2 SD).",
         11, color=MUTED)

    panel(fig, 24, 180, 748, 290, "Flagged in November 2026")
    headers = ["Product", "Issue", "Complaints", "12-month avg", "z"]
    widths = [116, 352, 86, 100, 70]
    body = [[r[0], short(r[1], 48), thousands(r[2]), f"{float(r[3]):,.1f}", f"{float(r[4]):.2f}"]
            for r in flagged]
    table(fig, 36, 206, sum(widths), headers, widths, body,
          [False, False, True, True, True], selected_row=0, row_h=26)

    panel(fig, 24, 482, 748, 214, "Click an issue in the table to see its history")
    ax = plot_area(fig, 70, 516, 470, 160)
    months = [r[0] for r in history]
    ax.plot(months, [r[1] for r in history], color=BLUE, linewidth=2, zorder=3)
    thr = [(m, float(t)) for m, _, t in history if t is not None]
    ax.plot([m for m, _ in thr], [t for _, t in thr], color=MUTED, linewidth=1.5,
            linestyle=(0, (4, 3)), zorder=2)
    ax.yaxis.grid(True, color=GRID, linewidth=0.8, zorder=0)
    ax.set_ylim(0, max(r[1] for r in history) * 1.15)
    month_axis(ax)
    series_end_label(ax, months[-1], history[-1][1], "Complaints", BLUE)
    series_end_label(ax, thr[-1][0], thr[-1][1], "Alert Threshold", MUTED)

    panel(fig, 784, 76, 472, 620, "Complaints per 100,000 residents, excl. credit reporting")
    text(fig, 796, 108, "Dec 2025 – Nov 2026, top 10", 11, color=MUTED)
    ax = plot_area(fig, 920, 138, 316, 545)
    hbar(ax, [r[0] for r in states], [float(r[1]) for r in states], lambda v: f"{v:,.1f}", 20)
    footer(fig, "Page 3, Early warning")
    return fig


def main() -> None:
    setup_logging("render_dashboard_mockups")
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    pages = {
        "01_trends_mockup.png": page_trends,
        "02_companies_mockup.png": page_companies,
        "03_early_warning_mockup.png": page_early_warning,
    }
    with psycopg.connect(db_conninfo()) as conn:
        for name, build in pages.items():
            fig = build(conn)
            path = OUT_DIR / name
            fig.savefig(path, dpi=DPI, facecolor=fig.get_facecolor())
            plt.close(fig)
            log.info("Wrote %s", path.relative_to(PROJECT_ROOT))


if __name__ == "__main__":
    main()
