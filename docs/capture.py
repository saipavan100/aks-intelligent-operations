"""Print the same self-contained learning guide for the web and PDF."""
from pathlib import Path
from playwright.sync_api import sync_playwright

root = "https://github.com/saipavan100/aks-intelligent-operations"
html = Path("docs/story.html").read_text(encoding="utf-8").replace("REPO_URL", root)
Path("AKS-Lab.html").write_text(html, encoding="utf-8")
with sync_playwright() as pw:
    browser = pw.chromium.launch(channel="chrome", args=["--no-sandbox"])
    page = browser.new_page()
    page.set_content(html)
    page.emulate_media(media="print")
    # Check diagrams and links before printing the fixed-size pages.
    assert page.locator("section").count() == 16
    assert page.locator("svg").count() == 4
    assert page.locator('a:not([href^="https://"])').count() == 0
    # Measure the last content block so a paragraph cannot overlap its footer.
    gaps = page.evaluate("""Array.from(document.querySelectorAll('section'), s => {
        const footer = s.querySelector('footer')
        return Math.floor(footer.getBoundingClientRect().top -
            footer.previousElementSibling.getBoundingClientRect().bottom)
    })""")
    print("Footer clearance", gaps)
    assert min(gaps) >= 6, "page overflow"
    page.pdf(path="AKS-Lab.pdf", print_background=True, prefer_css_page_size=True)
    browser.close()
