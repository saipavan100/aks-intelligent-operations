from playwright.sync_api import sync_playwright
from pathlib import Path
import base64

root = "https://github.com/saipavan100/aks-intelligent-operations"
html = Path("docs/story.html").read_text().replace("REPO_URL", root)
with sync_playwright() as pw:
    browser = pw.chromium.launch(channel="chrome", args=["--no-sandbox"])
    for run in ["51175552587", "51177345287", "51180859629"]:
        page = browser.new_page(viewport={"width": 1320, "height": 820})
        evidence = '<aside>Open the linked run for the original record. The public preview was unavailable.</aside>'
        try:
            response = page.goto(root + "/actions/runs/" + run, timeout=16000)
            if response.ok and page.url.startswith(root + "/actions/runs/" + run):
                main = page.locator("main").first
                main.wait_for(timeout=5000)
                if "Summary" in main.inner_text() and "run" in main.inner_text().lower():
                    main.scroll_into_view_if_needed()
                    box = main.bounding_box()
                    box["height"] = min(630, box["height"])
                    img = page.screenshot(clip=box, type="jpeg", quality=91)
                    evidence = '<img alt="GitHub Actions run summary" src="data:image/jpeg;base64,' + base64.b64encode(img).decode() + '"><figcaption>GitHub run summary captured after the lab.</figcaption>'
                    print("Captured", run)
        except Exception as exc:
            print("Unavailable", run, type(exc).__name__)
        page.close()
        html = html.replace("SHOT" + run, evidence)
    Path("AKS-Lab.html").write_text(html)
    page = browser.new_page()
    page.set_content(html)
    page.emulate_media(media="print")
    assert page.evaluate("Array.from(document.querySelectorAll('section')).every(e=>e.scrollHeight<=e.clientHeight+1 && e.lastElementChild.previousElementSibling.getBoundingClientRect().bottom < e.lastElementChild.getBoundingClientRect().top)"), "page overflow"
    page.pdf(path="AKS-Lab.pdf", print_background=True, prefer_css_page_size=True)
    browser.close()
