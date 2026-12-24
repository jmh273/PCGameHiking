# /// script
# requires-python = ">=3.12"
# dependencies = ["bleak==3.1.0"]
# ///
"""把手錶的步頻與心率傳給同一台電腦上的遊戲(127.0.0.1:47806),不存檔也不外傳。

用法:
  uv run tools/watch_link.py             連手錶;手錶先選「虛擬跑步」
  uv run tools/watch_link.py --play      連上後順便開遊戲;在哪個資料夾執行都可以
  uv run tools/watch_link.py --fake      不用手錶,重複踏步 20 秒、停 8 秒
  uv run tools/watch_link.py --check     自我檢查
"""
import asyncio, json, os, socket, subprocess, sys, time
from pathlib import Path

GAME = ("127.0.0.1", 47806)
RSC_SERVICE = "00001814-0000-1000-8000-00805f9b34fb"
RSC, HR = "00002a53-0000-1000-8000-00805f9b34fb", "00002a37-0000-1000-8000-00805f9b34fb"
NAMES = ("fenix", "fēnix", "garmin", "forerunner")
STALE = 3.0   # 手錶這麼多秒沒更新步頻,就當作停下
# 站著不動時手錶仍每秒送心率。這麼久什麼都沒收到就是斷了:人走遠再回來時,Windows 仍會說連線中。
SILENT = 5.0


class State:
    cadence, heart, updated = 0, 0, -STALE

    def __init__(self):
        self.heard = time.monotonic()   # 最後一次收到任何資料的時刻

    def on_step(self, data):   # 旗標 1 位元組、速度 2 位元組、步頻 1 位元組
        # Garmin 送的是單腳步數,加倍才和手錶畫面相同(fēnix 6X Pro 對照過)
        self.cadence, self.updated = data[3] * 2, time.monotonic()
        self.heard = self.updated

    def on_heart(self, data):
        self.heart = int.from_bytes(data[1:3], "little") if data[0] & 1 else data[1]
        self.heard = time.monotonic()

    def lost(self, now):
        return now - self.heard > SILENT

    def message(self, now):
        return {"cadence": self.cadence if now - self.updated < STALE else 0, "heart": self.heart}


class Link:
    """目前的連線:state 為 None 代表還在找手錶,tries 為這次找了幾次。"""
    state, tries = None, 0

    def message(self, now):
        return self.state.message(now) | {"linked": True} if self.state else {"cadence": 0, "heart": 0, "linked": False, "tries": self.tries}


async def broadcast(link):
    """一直把狀態告訴遊戲;還在找手錶時也送,畫面才能顯示重新連線中。每 0.1 秒一次,起步與停步才不會再多等。"""
    out, shown = socket.socket(socket.AF_INET, socket.SOCK_DGRAM), None
    while True:
        message = link.message(time.monotonic())
        out.sendto(json.dumps(message).encode(), GAME)
        if message != shown and link.state:
            print(time.strftime("  %H:%M:%S"), f"步頻 {message['cadence']:3d}  心率 {message['heart'] or '-'}")
        shown = message
        await asyncio.sleep(0.1)


async def find():
    from bleak import BleakScanner
    def is_watch(device, seen):
        name = (seen.local_name or device.name or "").lower()
        return RSC_SERVICE in seen.service_uuids or any(word in name for word in NAMES)
    return await BleakScanner.find_device_by_filter(is_watch, timeout=10)   # 一看到就回傳,馬上連線較容易成功


def play():
    """開遊戲。先連手錶再開:這台電腦在遊戲開著時很難連上。"""
    root = Path(__file__).resolve().parent.parent
    version = json.loads((root / "tools/godot-version.json").read_text("utf-8"))["version"]
    godot = os.environ.get("GODOT") or rf"C:\tools\godot\{version}\Godot_v{version}-stable_win64_console.exe"
    if not Path(godot).exists():
        print(f"找不到 Godot:{godot},請自行開啟遊戲")
        return
    subprocess.Popen([godot, "--path", str(root)], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    print("遊戲開啟中,選好路線後開始踏步")


async def connect(game):
    from bleak import BleakClient
    from bleak.exc import BleakBluetoothNotAvailableError, BleakError
    waiting, met, link = False, False, Link()   # met:這次執行曾經連上過
    sender = asyncio.create_task(broadcast(link))   # 留著參照,工作才不會被回收
    while True:
        try:
            if not waiting:
                print("找手錶中(手錶請停在「虛擬跑步」畫面,Ctrl+C 結束)……")
                waiting = True
            watch = await find()
            if not watch:
                link.tries += 1
                continue
            # 實測成功時約 4 秒,超過就不會成功,因此早點放棄重試。
            async with BleakClient(watch, timeout=8) as client:
                state, waiting = State(), False
                await client.start_notify(RSC, lambda _, data: state.on_step(data))
                try:
                    await client.start_notify(HR, lambda _, data: state.on_heart(data))
                except BleakError as error:
                    print("收不到心率:", error)
                link.state, link.tries, met = state, 0, True
                print("已連線:", watch.name)
                if game:
                    game = False
                    play()
                while client.is_connected and not state.lost(time.monotonic()):
                    await asyncio.sleep(0.2)
                link.state = None   # 先告訴遊戲斷線;收掉舊連線可能要好幾秒
                print("手錶斷線,重新尋找")
        except BleakBluetoothNotAvailableError:
            reason = "這台電腦沒有可用的藍牙。請確認 VMware 已把 Intel Bluetooth 連到虛擬機,且 Windows 的藍牙已開啟。"
            if not met:
                sys.exit(reason)
            link.state = None
            link.tries += 1
            print(reason + "恢復後會自動重連。")   # 虛擬機的藍牙偶爾會短暫消失
            waiting = False
            await asyncio.sleep(5)
        except TimeoutError:
            link.state = None
            link.tries += 1
            print(f"  第 {link.tries} 次沒連上,重試中")
            if link.tries % 5 == 0:
                print("  手錶請靠近電腦,關掉手機藍牙,或退出「虛擬跑步」再重新進入。")
        except (BleakError, OSError) as error:
            link.state = None
            link.tries += 1
            print("連線失敗,稍後重試:", error)
            waiting = False
            await asyncio.sleep(1)


async def fake():
    print("假的步頻:踏步 20 秒、停 8 秒,重複進行(Ctrl+C 結束)")
    link, begin = Link(), time.monotonic()
    link.state = State()
    sender = asyncio.create_task(broadcast(link))
    while not sender.done():
        now = time.monotonic()
        link.state.cadence, link.state.heart, link.state.updated = (120, 110, now) if (now - begin) % 28 < 20 else (0, 95, now)
        await asyncio.sleep(0.1)


def check():
    state = State()
    assert state.message(time.monotonic())["cadence"] == 0
    state.on_step(bytes([0, 0, 2, 88])); state.on_heart(bytes([0, 72]))
    assert state.message(state.updated + 1) == {"cadence": 176, "heart": 72}
    assert state.message(state.updated + STALE)["cadence"] == 0, "手錶不再更新就當作停下"
    state.on_heart(bytes([1, 44, 1])); assert state.heart == 300
    assert not state.lost(state.heard + 5) and state.lost(state.heard + SILENT + 1), "太久沒有資料就重連"

    link = Link(); link.tries = 3
    assert link.message(0) == {"cadence": 0, "heart": 0, "linked": False, "tries": 3}
    link.state = state
    assert link.message(state.updated)["linked"] and link.message(state.updated)["cadence"] == 176
    print("OK")


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8", line_buffering=True); sys.stderr.reconfigure(encoding="utf-8")
    try:
        check() if "--check" in sys.argv else asyncio.run(fake() if "--fake" in sys.argv else connect("--play" in sys.argv))
    except KeyboardInterrupt:
        pass
