from playwright.sync_api import sync_playwright
from pathlib import Path
import base64
root="https://github.com/saipavan100/aks-intelligent-operations"
def photo(name):
    return '<img src="data:image/jpeg;base64,'+base64.b64encode(Path(name+'.jpg').read_bytes()).decode()+'">'
with sync_playwright() as pw:
    browser=pw.chromium.launch(channel="chrome",args=["--no-sandbox"])
    page=browser.new_page(viewport={"width":1000,"height":780})
    page.on("pageerror", lambda e: print(str(e)))
    page.goto("http://127.0.0.1:8080")
    page.get_by_text("Connected",exact=True).wait_for()
    page.get_by_placeholder("What went wrong?").fill("Checkout API is timing out")
    page.get_by_text("Report incident").click()
    page.get_by_text("Checkout API is timing out").wait_for()
    page.screenshot(path="open.jpg",quality=87)
    page.get_by_role("button",name="Resolve",exact=True).first.click()
    page.get_by_role("button",name="Resolve",exact=True).first.wait_for(state="hidden")
    page.screenshot(path="closed.jpg",quality=87)
    html=Path("docs/story.html").read_text().replace("OPEN_SHOT",photo("open")).replace("CLOSED_SHOT",photo("closed")).replace("REPO_URL",root)
    page.set_content(html)
    page.emulate_media(media="print")
    assert page.evaluate("Array.from(document.querySelectorAll('section')).every(e=>e.scrollHeight<=e.clientHeight+1)"), "page overflow"
    page.pdf(path="AKS-Lab.pdf",print_background=True,prefer_css_page_size=True)
    browser.close()
