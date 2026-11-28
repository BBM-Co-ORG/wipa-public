#!/usr/bin/env python3
"""
Lightweight local OpenThai 2.0 ASR Streaming server for Wipa (วิภา).
Implements the same protocol as iapp/OpenThai2.0-ASR-Streaming:
  - GET  /health
  - POST /v1/transcribe   (batch audio file transcription)
  - WS   /v1/live         (real-time 16kHz 16-bit mono PCM streaming)
  - WS   /v1/stream       (single-utterance streaming)

Model weights are stored EXTERNALLY at:
  ~/Library/Application Support/Wipa/Models/openthai2.0-asr-streaming/
(Never bundled inside Wipa.app!)
"""

import asyncio
import json
import logging
import os
import subprocess
import tempfile
import wave
from contextlib import asynccontextmanager
from pathlib import Path
from typing import Optional

import numpy as np
from fastapi import FastAPI, File, UploadFile, WebSocket, WebSocketDisconnect
from fastapi.responses import JSONResponse

try:
    import sherpa_onnx
except ImportError:
    sherpa_onnx = None

logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s [Wipa-ASR] %(levelname)s %(message)s",
)
logger = logging.getLogger("wipa.asr")

MODEL_DIR = Path(
    os.environ.get(
        "WIPA_OPENTHAI_ASR_DIR",
        Path.home() / "Library/Application Support/Wipa/Models/openthai2.0-asr-streaming",
    )
)

_recognizer = None
_load_error: Optional[str] = None


def _find_file(directory: Path, patterns: list[str]) -> Optional[Path]:
    for pat in patterns:
        matches = sorted(directory.glob(pat))
        if matches:
            return matches[0]
    return None


def get_recognizer():
    global _recognizer, _load_error
    if _recognizer is not None:
        return _recognizer
    if sherpa_onnx is None:
        _load_error = "sherpa-onnx is not installed. Run scripts/setup-openthai-asr.sh first."
        raise RuntimeError(_load_error)
    if not MODEL_DIR.exists():
        _load_error = f"Model directory not found: {MODEL_DIR}. Run scripts/setup-openthai-asr.sh first."
        raise RuntimeError(_load_error)

    encoder = _find_file(MODEL_DIR, ["encoder*int8*.onnx", "encoder*.onnx"])
    decoder = _find_file(MODEL_DIR, ["decoder*int8*.onnx", "decoder*.onnx"])
    joiner = _find_file(MODEL_DIR, ["joiner*int8*.onnx", "joiner*.onnx"])
    tokens = _find_file(MODEL_DIR, ["tokens.txt", "*.txt"])

    if not all([encoder, decoder, joiner, tokens]):
        _load_error = (
            f"Missing OpenThai ONNX transducer files in {MODEL_DIR}. "
            f"Found encoder={encoder}, decoder={decoder}, joiner={joiner}, tokens={tokens}"
        )
        raise RuntimeError(_load_error)

    logger.info("Loading OpenThai 2.0 ASR Streaming ONNX model from %s ...", MODEL_DIR)
    _recognizer = sherpa_onnx.OnlineRecognizer.from_transducer(
        tokens=str(tokens),
        encoder=str(encoder),
        decoder=str(decoder),
        joiner=str(joiner),
        num_threads=int(os.environ.get("WIPA_ASR_THREADS", "2")),
        sample_rate=16000,
        feature_dim=128,
        decoding_method="greedy_search",
        blank_penalty=0.0,
        provider="cpu",
        model_type="",
    )
    _load_error = None
    logger.info("OpenThai 2.0 ASR Streaming recognizer ready!")
    return _recognizer


def _create_configured_stream(recognizer):
    stream = recognizer.create_stream()
    lang = os.environ.get("WIPA_ASR_LANGUAGE", "th-mix")
    stream.set_option("language", lang)
    return stream


@asynccontextmanager
async def lifespan(app: FastAPI):
    # Preload the ONNX model at startup so the first WebSocket connection never stalls
    try:
        await asyncio.to_thread(get_recognizer)
    except Exception as exc:
        logger.error("Failed to preload OpenThai ASR model: %s", exc)
    yield


app = FastAPI(title="Wipa OpenThai 2.0 ASR Streaming Server", lifespan=lifespan)


@app.get("/health")
def health():
    files_present = MODEL_DIR.exists() and any(MODEL_DIR.glob("*.onnx"))
    ready = _recognizer is not None
    return {
        "status": "ok" if ready else ("error" if _load_error else "loading"),
        "ready": ready,
        "files_present": files_present,
        "model_dir": str(MODEL_DIR),
        "sherpa_onnx_installed": sherpa_onnx is not None,
        "error": _load_error,
    }


def _decode_audio_to_float32_16k(raw_bytes: bytes, suffix: str) -> np.ndarray:
    with tempfile.NamedTemporaryFile(suffix=suffix, delete=True) as tmp_in:
        tmp_in.write(raw_bytes)
        tmp_in.flush()
        with tempfile.NamedTemporaryFile(suffix=".wav", delete=True) as tmp_out:
            cmd_af = [
                "/usr/bin/afconvert",
                "-f", "WAVE",
                "-d", "LEI16@16000",
                "-c", "1",
                tmp_in.name,
                tmp_out.name,
            ]
            res = subprocess.run(cmd_af, capture_output=True)
            if res.returncode != 0:
                subprocess.run(
                    ["ffmpeg", "-y", "-i", tmp_in.name, "-ar", "16000", "-ac", "1", "-f", "wav", tmp_out.name],
                    check=True,
                    capture_output=True,
                )
            with wave.open(tmp_out.name, "rb") as wf:
                frames = wf.readframes(wf.getnframes())
            pcm = np.frombuffer(frames, dtype=np.int16).astype(np.float32) / 32768.0
            return pcm


def _decode_full_samples(recognizer, samples: np.ndarray) -> str:
    stream = _create_configured_stream(recognizer)
    # Feed in 0.5s chunks for steady constant-memory streaming
    step = 8000
    for i in range(0, len(samples), step):
        stream.accept_waveform(16000, samples[i : i + step])
        while recognizer.is_ready(stream):
            recognizer.decode_stream(stream)
    tail = np.zeros(int(16000 * 0.5), dtype=np.float32)
    stream.accept_waveform(16000, tail)
    stream.input_finished()
    while recognizer.is_ready(stream):
        recognizer.decode_stream(stream)
    return recognizer.get_result(stream).strip()


@app.post("/v1/transcribe")
async def transcribe_file(file: UploadFile = File(...)):
    try:
        recognizer = await asyncio.to_thread(get_recognizer)
        raw = await file.read()
        suffix = Path(file.filename or "audio.m4a").suffix or ".m4a"
        samples = await asyncio.to_thread(_decode_audio_to_float32_16k, raw, suffix)
        text = await asyncio.to_thread(_decode_full_samples, recognizer, samples)
        logger.info("POST /v1/transcribe -> %d samples -> %d chars", len(samples), len(text))
        return {"text": text}
    except Exception as exc:
        logger.exception("POST /v1/transcribe failed")
        return JSONResponse(status_code=500, content={"error": str(exc)})


def _step_stream_chunk(recognizer, stream, pcm_bytes: bytes) -> str:
    pcm_int16 = np.frombuffer(pcm_bytes, dtype=np.int16)
    samples = pcm_int16.astype(np.float32) / 32768.0
    stream.accept_waveform(16000, samples)
    while recognizer.is_ready(stream):
        recognizer.decode_stream(stream)
    return recognizer.get_result(stream).strip()


def _finish_stream(recognizer, stream) -> str:
    tail = np.zeros(int(16000 * 0.45), dtype=np.float32)
    stream.accept_waveform(16000, tail)
    stream.input_finished()
    while recognizer.is_ready(stream):
        recognizer.decode_stream(stream)
    return recognizer.get_result(stream).strip()


async def _handle_ws(ws: WebSocket):
    await ws.accept()
    logger.info("WebSocket client connected")
    try:
        recognizer = await asyncio.to_thread(get_recognizer)
    except Exception as exc:
        logger.error("WebSocket recognizer error: %s", exc)
        await ws.send_text(json.dumps({"error": str(exc)}, ensure_ascii=False))
        await ws.close(code=1011)
        return

    stream = _create_configured_stream(recognizer)
    last_text = ""
    total_bytes = 0

    try:
        while True:
            msg = await ws.receive()
            if msg.get("type") == "websocket.disconnect":
                break

            if msg.get("bytes"):
                chunk = msg["bytes"]
                total_bytes += len(chunk)
                text = await asyncio.to_thread(_step_stream_chunk, recognizer, stream, chunk)
                if text != last_text:
                    last_text = text
                    await ws.send_text(json.dumps({"text": text, "is_final": False}, ensure_ascii=False))

            elif msg.get("text"):
                try:
                    payload = json.loads(msg["text"])
                except Exception:
                    payload = {}
                if payload.get("type") == "eof":
                    final_text = await asyncio.to_thread(_finish_stream, recognizer, stream)
                    logger.info("WebSocket EOF: received %d bytes -> %d chars", total_bytes, len(final_text))
                    await ws.send_text(json.dumps({"text": final_text, "is_final": True}, ensure_ascii=False))
                    await ws.close(code=1000)
                    return
    except WebSocketDisconnect:
        logger.info("WebSocket disconnected (received %d bytes)", total_bytes)
    except Exception as exc:
        logger.exception("WebSocket streaming error")
        try:
            await ws.send_text(json.dumps({"error": str(exc)}, ensure_ascii=False))
            await ws.close(code=1011)
        except Exception:
            pass


@app.websocket("/v1/live")
async def ws_live(ws: WebSocket):
    await _handle_ws(ws)


@app.websocket("/v1/stream")
async def ws_stream(ws: WebSocket):
    await _handle_ws(ws)
