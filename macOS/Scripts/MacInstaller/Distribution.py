"""Create the branded system Installer fallback from a clean component."""
import sys
from pathlib import Path
from xml.etree import ElementTree as ET

source, resources, version = sys.argv[1:]
doc = ET.parse(source)
root = doc.getroot()
root.find("options").set("hostArchitectures", "arm64")
ET.SubElement(root, "title").text = f"VGN Studio {version}"
ET.SubElement(root, "background", file="LogoMark.png", alignment="bottomleft", scaling="none")
ET.SubElement(root, "background-darkAqua", file="LogoMark.png", alignment="bottomleft", scaling="none")
ET.SubElement(root, "welcome", file="Welcome.html")
ET.SubElement(root, "conclusion", file="Conclusion.html")
ET.SubElement(root, "domains", enable_localSystem="true", enable_anywhere="false", enable_currentUserHome="false")
volume = ET.SubElement(root, "volume-check")
ET.SubElement(ET.SubElement(volume, "allowed-os-versions"), "os-version", min="13.0")
# Ask the system installer to close any existing copy before updating it.
pkg = root.find("pkg-ref")
ET.SubElement(ET.SubElement(pkg, "must-close"), "app", id="local.vgnstudio.app")
doc.write(source, encoding="utf-8", xml_declaration=True)

pages = {
    "zh-Hant": [
        ("歡迎使用 VGN Studio", "調整 Dragonfly 3 Master 的 DPI、回報率與感測器設定。安裝後，您可以從選單列快速切換 DPI。",
         "請先結束執行中的 VGN Studio。按一下「繼續」，將 App 安裝到「應用程式」資料夾。"),
        ("安裝完成", "從「應用程式」開啟 VGN Studio，透過 USB 傳輸線或 2.4G 接收器連接 Dragonfly 3 Master。",
         "若系統提示需要權限，請前往「系統設定」中的「隱私權與安全性」，允許 VGN Studio 使用「輸入監控」。")
    ],
    "zh-Hans": [
        ("欢迎使用 VGN Studio", "自定义 Dragonfly 3 Master 的 DPI、回报率和传感器设置。您还可以从菜单栏快速切换 DPI。",
         "更新前请退出 VGN Studio。点按“继续”，按提示将 App 安装到“应用程序”文件夹。"),
        ("安装完成", "从“应用程序”打开 VGN Studio，通过 USB 数据线或 2.4G 接收器连接 Dragonfly 3 Master。",
         "如果系统提示需要权限，请在“系统设置”中的“隐私与安全性”下，为 VGN Studio 开启“输入监控”。")
    ],
    "en": [
        ("Welcome to VGN Studio", "Tune the DPI, polling rate and sensor on your Dragonfly 3 Master. Switch DPI directly from the menu bar.",
         "Quit VGN Studio before updating. Click Continue to install the app in Applications."),
        ("Installation complete", "Open VGN Studio from Applications. Connect your Dragonfly 3 Master with a USB cable or the 2.4G receiver.",
         "If prompted, allow Input Monitoring under Privacy &amp; Security in System Settings.")
    ]
}
for language, content in pages.items():
    path = Path(resources) / (language + ".lproj")
    path.mkdir()
    for page, (heading, intro, tip) in zip(["Welcome", "Conclusion"], content):
        (path / (page + ".html")).write_text(f"""<!doctype html>
<html lang="{language}"><head><meta charset="UTF-8"><style>
body {{ font: 14px -apple-system, Helvetica, sans-serif; margin: 12px; }}
p {{ margin: 12px 0; line-height: 1.4; }}
h1 {{ font-size: 22px; margin: 12px 0; }} b {{ color: #5062b3; font-size: 12px; }}

</style></head><body>
<p><b>KIZAKI WORKS &nbsp; / &nbsp; VGN STUDIO</b></p>
<h1>{heading}</h1><p>{intro}</p><p>{tip}</p>
<p><b>v{version} &nbsp; · &nbsp; Apple Silicon &nbsp; · &nbsp; macOS 13+</b></p>
</body></html>""", encoding="utf-8")
