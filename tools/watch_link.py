# /// script
# requires-python = ">=3.12"
# dependencies = ["bleak==3.1.0"]
# ///
"""把手錶的步頻與心率傳給同一台電腦上的遊戲(127.0.0.1:47806),不存檔也不外傳。

用法:
  uv run tools/watch_link.py             連手錶;手錶先選「虛擬跑步」
  uv run tools/watch_link.py --fake      不用手錶,重複踏步 20 秒、停 8 秒
  uv run tools/watch_link.py --check     自我檢查
"""
import asyncio, json, socket, sys, time

GAME = ("127.0.0.1", 47806)
RSC_SERVICE = "00001814-0000-1000-8000-00805f9b34fb"
RSC, HR = "00002a53-0000-1000-8000-00805f9b34fb", "00002a37-0000-1000-8000-00805f9b34fb"
NAMES = ("fenix", "fēnix", "garmin", "forerunner")
STALE = 3.0   # 手錶這麼多秒沒更新步頻,就當作停下


class State:
    cadence, heart, updated = 0, 0, -STALE

    def on_step(self, data):   # 旗標 1 位元組、速度 2 位元組、步頻 1 位元組
        self.cadence, self.updated = data[3], time.monotonic()

    def on_heart(self, data):
        self.heart = int.from_bytes(data[1:3], "little") if data[0] & 1 else data[1]

    def message(self, now):
        return {"cadence": self.cadence if now - self.updated < STALE else 0, "heart": self.heart}


async def send(state, alive):
    out = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    shown = None
    while alive():
        message = state.message(time.monotonic())
        out.sendto(json.dumps(message).encode(), GAME)
        if message != shown:
            print(f"  步頻 {message['cadence']:3d}  心率 {message['heart'] or '-'}")
            shown = message
        await asyncio.sleep(0.5)


async def find():
    from bleak import BleakScanner
    found = (await BleakScanner.discover(8, return_adv=True)).values()
    named = [(d, a.local_name or d.name or "", a.service_uuids) for d, a in found]
    named.sort(key=lambda item: RSC_SERVICE not in item[2])
    return next((d for d, name, services in named if RSC_SERVICE in services or any(w in name.lower() for w in NAMES)), None)


async def link():
    from bleak import BleakClient
    from bleak.exc import BleakBluetoothNotAvailableError, BleakError
    waiting = False
    while True:
        try:
            if not waiting:
                print("找手錶中(手錶請停在「虛擬跑步」畫面,Ctrl+C 結束)……")
                waiting = True
            watch = await find()
            if not watch:
                continue
            async with BleakClient(watch, timeout=30) as client:
                state, waiting = State(), False
                await client.start_notify(RSC, lambda _, data: state.on_step(data))
                try:
                    await client.start_notify(HR, lambda _, data: state.on_heart(data))
                except BleakError as error:
                    print("收不到心率:", error)
                print("已連線:", watch.name)
                await send(state, lambda: client.is_connected)
            print("手錶斷線,重新尋找")
        except BleakBluetoothNotAvailableError:
            sys.exit("這台電腦沒有可用的藍牙。請確認 VMware 已把 Intel Bluetooth 連到虛擬機,且 Windows 的藍牙已開啟。")
        except (BleakError, TimeoutError, OSError) as error:
            print("連線失敗,稍後重試:", error)
            waiting = False
            await asyncio.sleep(3)


async def fake():
    print("假的步頻:踏步 20 秒、停 8 秒,重複進行(Ctrl+C 結束)")
    state, begin = State(), time.monotonic()

    def alive():
        now = time.monotonic()
        state.cadence, state.heart, state.updated = (100, 110, now) if (now - begin) % 28 < 20 else (0, 95, now)
        return True
    await send(state, alive)


def check():
    state = State()
    assert state.message(time.monotonic())["cadence"] == 0
    state.on_step(bytes([0, 0, 2, 88])); state.on_heart(bytes([0, 72]))
    assert state.message(state.updated + 1) == {"cadence": 88, "heart": 72}
    assert state.message(state.updated + STALE)["cadence"] == 0, "手錶不再更新就當作停下"
    state.on_heart(bytes([1, 44, 1])); assert state.heart == 300
    print("OK")


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8", line_buffering=True); sys.stderr.reconfigure(encoding="utf-8")
    try:
        check() if "--check" in sys.argv else asyncio.run(fake() if "--fake" in sys.argv else link())
    except KeyboardInterrupt:
        pass
