# Ejecuta este script en tu Windows (pip install websockets) si quieres que el celular
# abra URLs, bloquee pantalla o ejecute acciones reales directamente en tu PC.
import asyncio
import json
import os
import webbrowser
import websockets

WS_URL = "ws://localhost:8005/ws"

async def escuchar_harvis():
    print("🤖 Agente Host Windows de H.A.R.V.I.S. conectado...")
    while True:
        try:
            async with websockets.connect(WS_URL) as ws:
                while True:
                    msg = json.loads(await ws.recv())
                    if msg.get("tipo") == "ejecutar_en_host":
                        accion = msg.get("accion", {})
                        tipo = accion.get("tipo")
                        val = accion.get("valor", "")
                        print(f"⚡ Ejecutando orden en Windows: {tipo} -> {val}")
                        if tipo == "abrir_web":
                            webbrowser.open(val)
                        elif tipo == "energia" and val == "bloquear":
                            os.system("rundll32.exe user32.dll,LockWorkStation")
                        elif tipo == "energia" and val == "apagar_60":
                            os.system("shutdown /s /t 3600")
                        elif tipo == "energia" and val == "cancelar":
                            os.system("shutdown /a")
        except Exception:
            await asyncio.sleep(3)

if __name__ == "__main__":
    asyncio.run(escuchar_harvis())
