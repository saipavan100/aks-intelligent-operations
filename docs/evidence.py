"""Capture public GitHub run summaries without credentials, log downloads or edits."""
import base64
from datetime import datetime, timezone
from html import escape
import os
from pathlib import Path
import re


ROOT = "https://github.com/saipavan100/aks-intelligent-operations/actions/runs/"
OUT = Path("evidence")


def run_ids(value):
    ids = list(dict.fromkeys(item.strip() for item in value.split(",")))
    if not 1 <= len(ids) <= 6 or not all(re.fullmatch(r"[1-9][0-9]{0,18}", i) for i in ids):
        raise ValueError("Expected one to six numeric run IDs")
    return ids


def capture(browser, run):
    # A fresh, unsigned context has no access to private build output.
    page = browser.new_page(viewport={"width": 1340, "height": 860}, color_scheme="light")
    url = ROOT + run
    allowed = re.compile(re.escape(url) + r"(?:/job/[0-9]+)?")

    def restrict(route):
        req = route.request
        if req.is_navigation_request() and not allowed.fullmatch(req.url):
            route.abort()
        elif "/logs" in req.url or "/artifacts/" in req.url:
            route.abort()
        else:
            route.continue_()

    page.route("**/*", restrict)
    try:
        response = page.goto(url, wait_until="domcontentloaded")
        if not response or not response.ok or page.url != url:
            raise RuntimeError(f"Cannot verify run {run}")
        links = page.locator(f'a[href*="/actions/runs/{run}/job/"]')
        links.first.wait_for(state="attached", timeout=15000)
        jobs = {}
        for item in links.evaluate_all("els => els.map(e => [e.href, e.innerText.trim()])"):
            link, label = item
            link = link.split("#")[0].split("?")[0]
            if allowed.fullmatch(link) and link != url:
                jobs.setdefault(link, label[:70] or "Job " + link.rsplit("/", 1)[1])
        if not jobs:
            raise RuntimeError(f"No public jobs found for {run}")
        yield url, "Workflow overview", page.screenshot()
        for link, label in list(jobs.items())[:12]:
            try:
                response = page.goto(link, wait_until="load", timeout=18000)
                if not response or not response.ok or page.url != link:
                    raise RuntimeError("Unavailable job")
                # Do not click a step or expand logs. Require the anonymous access barrier.
                if not re.search(r"sign in to view logs|sign in to view the logs",
                                 page.locator("body").inner_text(), re.I):
                    raise RuntimeError("Unverified log visibility")
                yield link, label, page.screenshot()
            except Exception:
                # Preserve the real run overview even when GitHub gates a job page.
                print("Skipped inaccessible job", link.rsplit("/", 1)[1])
                yield link, label, None
    finally:
        page.context.close()


def main():
    from playwright.sync_api import sync_playwright

    ids = run_ids(os.environ.get("RUN_IDS", "51330164458"))
    OUT.mkdir(exist_ok=True)
    stamp = datetime.now(timezone.utc).strftime("%Y-%m-%d %H:%M UTC")
    sections = []
    with sync_playwright() as pw:
        browser = pw.chromium.launch(channel="chrome")
        for run in ids:
            for url, label, image in capture(browser, run):
                title = escape(label)
                if not image:
                    sections[-1] += f' <a href="{url}">{title} (link only)</a>'
                    continue
                name = f"{len(sections)+1:02d}-{run}-{url.rsplit('/', 1)[1]}.png"
                (OUT / name).write_bytes(image)
                encoded = base64.b64encode(image).decode("ascii")
                sections.append(f'<small>GITHUB ACTIONS / RUN {run} / {stamp}</small>'
                                f'<h1>{title}</h1><img alt="{title}" src="data:image/png;base64,{encoded}">'
                                f'<p><a href="{url}">Open the original record</a></p>')
        style = """<!doctype html><html lang="en"><meta charset="utf-8">
        <title>AKS lab workflow evidence</title><style>
        @page{size:1440px 1190px;margin:0}body{font:21px Arial;color:#183750;margin:0}
        section{padding:42px;max-width:1340px;margin:auto;break-after:page}
        section:last-child{break-after:auto}small,a{color:#036756}
        h1{margin:12px 0;font-size:32px}img{width:100%;border:1px solid #cedde3}
        a{margin-right:12px}p{margin:12px 0}</style>"""
        html = style + "".join(f"<section>{s}</section>" for s in sections) + "</html>"
        (OUT / "Workflow-evidence.html").write_text(html, encoding="utf-8")
        report = browser.new_page(viewport={"width": 1440, "height": 1190})
        report.set_content(html)
        report.emulate_media(media="print")
        assert report.evaluate("Array.from(document.images).every(i=>i.naturalWidth>0)")
        assert report.evaluate("Array.from(document.querySelectorAll('section')).every(s=>s.scrollHeight<1190)")
        report.pdf(path=OUT / "Workflow-evidence.pdf", print_background=True, prefer_css_page_size=True)
        browser.close()
    print(f"Captured {len(sections)} screenshots for {len(ids)} runs")


if __name__ == "__main__":
    main()
