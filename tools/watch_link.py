# /// script
# requires-python = ">=3.12"
# dependencies = ["bleak==3.1.0"]
# ///
"""把手錶或手機的步頻(手錶另有心率)傳給同一台電腦上的遊戲(127.0.0.1:47806),不存檔也不外傳。

用法:
  uv run tools/watch_link.py             連手錶;手錶先選「虛擬跑步」
  uv run tools/watch_link.py --phone     改連手機;手機先在「行山計步」(mobile/)按「開始」
  uv run tools/watch_link.py --game      由遊戲啟動:標準輸入關閉時斷開手錶並結束
  uv run tools/watch_link.py --fake      不用手錶,重複踏步 20 秒、停 8 秒
  uv run tools/watch_link.py --check     自我檢查
"""
import asyncio, json, os, socket, sys, time

GAME = ("127.0.0.1", 47806)
RSC_SERVICE = "00001814-0000-1000-8000-00805f9b34fb"
RSC, HR = "00002a53-0000-1000-8000-00805f9b34fb", "00002a37-0000-1000-8000-00805f9b34fb"
# 手機 App 廣播的識別碼,與 mobile/ 的 RunningSensor.APP 相同
PHONE = "7c1e4a52-6d0b-4a8e-9a35-1f0c5e8b2d47"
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
    state, tries, bluetooth, source = None, 0, True, "watch"

    def message(self, now):
        return {"from": self.source} | (self.state.message(now) | {"linked": True} if self.state else {"cadence": 0, "heart": 0, "linked": False, "tries": self.tries, "bluetooth": self.bluetooth})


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


def is_wanted(name, services, phone):
    if phone or PHONE in services:
        return phone and PHONE in services
    return RSC_SERVICE in services or any(word in (name or "").lower() for word in NAMES)


async def find(phone):
    from bleak import BleakScanner
    return await BleakScanner.find_device_by_filter(
        lambda device, seen: is_wanted(seen.local_name or device.name, seen.service_uuids, phone), timeout=10)   # 一看到就回傳,馬上連線較容易成功


async def connect(phone):
    device, ready = ("手機", "請在手機的「行山計步」按「開始」") if phone else ("手錶", "手錶請停在「虛擬跑步」畫面")
    from bleak import BleakClient
    from bleak.exc import BleakBluetoothNotAvailableError, BleakError
    waiting, link = False, Link()
    link.source = "phone" if phone else "watch"
    sender = asyncio.create_task(broadcast(link))   # 留著參照,工作才不會被回收
    while True:
        try:
            if not waiting:
                print(f"找{device}中({ready},Ctrl+C 結束)……")
                waiting = True
            watch = await find(phone)
            link.bluetooth = True
            if not watch:
                link.tries += 1
                continue
            # 實測成功時約 4 秒,超過就不會成功,因此早點放棄重試。
            async with BleakClient(watch, timeout=8) as client:
                state, waiting = State(), False
                await client.start_notify(RSC, lambda _, data: state.on_step(data))
                if not phone:
                    try:
                        await client.start_notify(HR, lambda _, data: state.on_heart(data))
                    except BleakError as error:
                        print("收不到心率:", error)
                link.state, link.tries = state, 0
                print("已連線:", watch.name)
                while client.is_connected and not state.lost(time.monotonic()):
                    await asyncio.sleep(0.2)
                link.state = None   # 先告訴遊戲斷線;收掉舊連線可能要好幾秒
                print(f"{device}斷線,重新尋找")
        except BleakBluetoothNotAvailableError:
            reason = "這台電腦沒有可用的藍牙。請確認 VMware 已把 Intel Bluetooth 連到虛擬機,且 Windows 的藍牙已開啟。"
            link.state, link.bluetooth = None, False
            link.tries += 1
            print(reason + "恢復後會自動重連。")   # 虛擬機的藍牙偶爾會短暫消失
            waiting = False
            await asyncio.sleep(5)
        except TimeoutError:
            link.state = None
            link.tries += 1
            print(f"  第 {link.tries} 次沒連上,重試中")
            if link.tries % 5 == 0 and not phone:
                print("  手錶請靠近電腦,關掉手機藍牙,或退出「虛擬跑步」再重新進入。")
        except (BleakError, OSError) as error:
            link.state = None
            link.tries += 1
            print("連線失敗,稍後重試:", error)
            waiting = False
            await asyncio.sleep(1)


async def serve(phone):
    """遊戲關閉標準輸入(或整個結束)時,先正常斷開手錶再結束;直接砍掉的話,下一次常常連不上。"""
    work = asyncio.create_task(connect(phone))
    closed = asyncio.create_task(asyncio.to_thread(sys.stdin.buffer.read))
    await asyncio.wait({work, closed}, return_when=asyncio.FIRST_COMPLETED)
    work.cancel()
    await asyncio.wait({work}, timeout=8)
    os._exit(0 if closed.done() else 1)   # 讀標準輸入的執行緒停不下來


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
    from bleak import BleakScanner
    BleakScanner()   # 打包版少了藍牙元件時在這裡就會失敗
    state = State()
    assert state.message(time.monotonic())["cadence"] == 0
    state.on_step(bytes([0, 0, 2, 88])); state.on_heart(bytes([0, 72]))
    assert state.message(state.updated + 1) == {"cadence": 176, "heart": 72}
    assert state.message(state.updated + STALE)["cadence"] == 0, "手錶不再更新就當作停下"
    state.on_heart(bytes([1, 44, 1])); assert state.heart == 300
    state.on_step(bytes.fromhex("0066013c")); assert state.cadence == 120, "和 mobile/ 的 StepsTest 同一筆範例"
    state.on_step(bytes([0, 0, 2, 88]))
    assert is_wanted("fenix 6X Pro", [], False) and is_wanted(None, [RSC_SERVICE], False)
    assert is_wanted(None, [PHONE], True) and not is_wanted(None, [PHONE], False), "找手錶時不會連到手機"
    assert not is_wanted("fenix 6X Pro", [RSC_SERVICE], True), "找手機時不會連到手錶"
    assert not state.lost(state.heard + 5) and state.lost(state.heard + SILENT + 1), "太久沒有資料就重連"

    link = Link(); link.tries = 3
    assert link.message(0) == {"from": "watch", "cadence": 0, "heart": 0, "linked": False, "tries": 3, "bluetooth": True}
    link.state = state
    assert link.message(state.updated)["linked"] and link.message(state.updated)["cadence"] == 176
    print("OK")


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8", line_buffering=True); sys.stderr.reconfigure(encoding="utf-8")
    if "--game" in sys.argv:
        sys.stdout = sys.stderr = open(os.devnull, "w", encoding="utf-8")
    try:
        check() if "--check" in sys.argv else asyncio.run(fake() if "--fake" in sys.argv else serve("--phone" in sys.argv) if "--game" in sys.argv else connect("--phone" in sys.argv))
    except KeyboardInterrupt:
        pass
