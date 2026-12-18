"""Offline art build. One DeepSeek text request and one fal image per new sheet."""
import json
import os
from pathlib import Path
import sys
import base64
import struct
from urllib.parse import urlparse

import httpx


def generate(name, brief, folder):
    folder.mkdir(parents=True, exist_ok=True)
    plan = folder / "plan.json"
    image = folder / "sheet.png"
    if image.exists():
        raise FileExistsError(image)
    if not plan.exists():
        prompt = f"""你是游戏VFX美术导演。设计原创技能《{name}》。{brief}
请给出一个JSON对象，keys为 stages (4条中文分镜短句), duration_ms (3500~4500), impact_at (0.58~0.7), color (主光颜色 #RRGGBB), prompt (给Z-Image Turbo的英文绘图提示词)。
prompt 必须清晰要求单张正方形游戏精灵图集，严格2x2，黑底，四个等大的独立正方形区，留纯黑安全边，不要文字、边框、背景环境或人物。逐格说明左上起势、右上成形、左下攻击、右下命中特效，四个轮廓必须完全不同。主体全貌清晰，明暗分明，电影级东方幻想厚涂，适合滤色叠加。"""
        response = httpx.post("https://api.deepseek.com/chat/completions",
            headers={"Authorization": "Bearer " + os.environ["DEEPSEEK_API_KEY"]},
            json={"model":"deepseek-flash", "thinking":{"type":"disabled"},
                  "messages":[{"role":"user","content":prompt}],
                  "response_format":{"type":"json_object"}, "max_tokens":1800}, timeout=120)
        response.raise_for_status()
        data = response.json()
        print(data["model"], data["usage"]["completion_tokens"], flush=True)
        obj = json.loads(data["choices"][0]["message"]["content"])
        plan.write_text(json.dumps(obj, ensure_ascii=False, indent=2), encoding="utf8")
    obj = json.loads(plan.read_text(encoding="utf8"))
    if not isinstance(obj["prompt"], str) or not 50 <= len(obj["prompt"]) <= 4800:
        raise ValueError("Invalid art prompt")
    response = httpx.post("https://fal.run/fal-ai/z-image/turbo",
        headers={"Authorization":"Key "+os.environ["FAL_KEY"]},
        json={"prompt":obj["prompt"],"image_size":{"width":1024,"height":1024},
              "num_images":1,"output_format":"png","sync_mode":True}, timeout=160)
    response.raise_for_status()
    url = response.json()["images"][0]["url"]
    if url.startswith("data:image/"):
        raw = base64.b64decode(url.split(",",1)[1])
    else:
        parsed = urlparse(url)
        if parsed.scheme != "https" or not (parsed.hostname or "").endswith((".fal.media",".fal.ai",".fal.run")):
            raise ValueError("Unexpected media host")
        result = httpx.get(url, timeout=60)
        result.raise_for_status()
        raw = result.content
    if not raw.startswith(b"\x89PNG\r\n\x1a\n") or struct.unpack(">II",raw[16:24]) != (1024,1024):
        raise ValueError("Expected 1024 square PNG")
    image.write_bytes(raw)


if __name__ == "__main__":
    generate(sys.argv[1], sys.argv[2], Path(sys.argv[3]))
