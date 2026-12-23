from playwright.sync_api import sync_playwright
from pathlib import Path
import base64

root = "https://github.com/saipavan100/aks-intelligent-operations"
html = Path("docs/story.html").read_text().replace("REPO_URL", root)
with sync_playwright() as pw:
    browser = pw.chromium.launch(channel="chrome", args=["--no-sandbox"])
    for run in ["51175552587", "51177345287", "51180859629", "51262519243"]:
        page = browser.new_page(viewport={"width": 1320, "height": 820})
        evidence = '<aside>Open the linked run for the original record. The public preview was unavailable.</aside>'
        try:
            response = page.goto(root + "/actions/runs/" + run, timeout=16000)
            if response.ok and page.url.startswith(root + "/actions/runs/" + run):
                main = page.locator("body")
                main.wait_for(timeout=5000)
                if "aks-intelligent-operations" in main.inner_text():
                    page.wait_for_timeout(1700)
                    box = main.bounding_box()
                    box.update(y=140, height=630)
                    img = page.screenshot(clip=box, type="jpeg", quality=91)
                    evidence = '<img alt="GitHub Actions run summary" src="data:image/jpeg;base64,' + base64.b64encode(img).decode() + '"><figcaption>GitHub run summary captured after the lab.</figcaption>'
                    print("Captured", run)
        except Exception as exc:
            print("Unavailable", run, type(exc).__name__)
        if not evidence.startswith("<img"):
            local = {"51175552587":"infra/dev/main.tf", "51177345287":".github/workflows/application-cd.yml", "51180859629":".github/workflows/terraform-destroy.yml","51262519243":".github/workflows/create.yml"}[run]
            import html as esc
            code = Path(local).read_text().splitlines()
            lines = code[-19:] if run != "51180859629" else code[:19]
            page.goto("about:blank")
            page.set_content('<body style="background:#10283b;color:white;padding:18px;font:22px monospace"><strong style="color:#7de2ca">'+local+'</strong><pre>'+esc.escape("\n".join(lines))+'</pre></body>')
            img = page.screenshot(clip={"x":0,"y":0,"width":1320,"height":600})
            evidence = '<img src="data:image/png;base64,'+base64.b64encode(img).decode()+'"><figcaption>Current repository excerpt rendered for this guide.</figcaption>'
        page.close()
        html = html.replace("SHOT" + run, evidence)
    Path("AKS-Lab.html").write_text(html)
    page = browser.new_page()
    page.set_content(html)
    page.emulate_media(media="print")
    assert page.evaluate("Array.from(document.querySelectorAll('section')).every(e=>e.scrollHeight<=e.clientHeight+1 && e.lastElementChild.previousElementSibling.getBoundingClientRect().bottom < e.lastElementChild.getBoundingClientRect().top)"), "page overflow"
    page.pdf(path="AKS-Lab.pdf", print_background=True, prefer_css_page_size=True)
    browser.close()
