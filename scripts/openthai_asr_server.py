#!/usr/bin/env python3
"""
Lightweight local OpenThai 2.0 ASR Streaming + Offline Speaker Diarization server for Wipa (วิภา).
Implements:
  - GET  /health
  - POST /v1/transcribe           (batch audio file transcription)
  - POST /v1/transcribe_diarized  (voiceprint speaker diarization + per-turn Thai ASR)
  - WS   /v1/live                 (real-time 16kHz 16-bit mono PCM streaming)
  - WS   /v1/stream               (single-utterance streaming)

All model weights are stored EXTERNALLY at:
  ~/Library/Application Support/Wipa/Models/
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
from fastapi import FastAPI, File, Form, UploadFile, WebSocket, WebSocketDisconnect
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

MODELS_ROOT = Path(
    os.environ.get(
        "WIPA_MODELS_ROOT",
        Path.home() / "Library/Application Support/Wipa/Models",
    )
)
MODEL_DIR = Path(
    os.environ.get(
        "WIPA_OPENTHAI_ASR_DIR",
        MODELS_ROOT / "openthai2.0-asr-streaming",
    )
)
DIARIZATION_DIR = Path(
    os.environ.get(
        "WIPA_DIARIZATION_DIR",
        MODELS_ROOT / "speaker-diarization",
    )
)

_recognizer = None
_load_error: Optional[str] = None
_diarizer = None
_diarization_error: Optional[str] = None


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


def _resolve_diarization_models() -> tuple[Optional[Path], Optional[Path]]:
    if not DIARIZATION_DIR.exists():
        return None, None
    seg = _find_file(
        DIARIZATION_DIR,
        [
            "sherpa-onnx-pyannote-segmentation-3-0/model.onnx",
            "sherpa-onnx-pyannote-segmentation-3-0/model.int8.onnx",
            "*segmentation*/model*.onnx",
        ],
    )
    emb = _find_file(
        DIARIZATION_DIR,
        [
            "nemo_en_titanet_small.onnx",
            "*titanet*.onnx",
            "*3dspeaker*.onnx",
        ],
    )
    return seg, emb


def get_diarizer(num_speakers: int = -1, threshold: float = 0.5):
    global _diarizer, _diarization_error
    if sherpa_onnx is None or not hasattr(sherpa_onnx, "OfflineSpeakerDiarization"):
        _diarization_error = "sherpa-onnx OfflineSpeakerDiarization is not available."
        raise RuntimeError(_diarization_error)

    seg, emb = _resolve_diarization_models()
    if not seg or not emb:
        _diarization_error = f"Speaker diarization models missing in {DIARIZATION_DIR}. Run scripts/setup-openthai-asr.sh."
        raise RuntimeError(_diarization_error)

    threads = int(os.environ.get("WIPA_DIARIZATION_THREADS", "2"))
    config = sherpa_onnx.OfflineSpeakerDiarizationConfig(
        segmentation=sherpa_onnx.OfflineSpeakerSegmentationModelConfig(
            pyannote=sherpa_onnx.OfflineSpeakerSegmentationPyannoteModelConfig(
                model=str(seg)
            ),
            num_threads=threads,
            provider="cpu",
        ),
        embedding=sherpa_onnx.SpeakerEmbeddingExtractorConfig(
            model=str(emb),
            num_threads=threads,
            provider="cpu",
        ),
        clustering=sherpa_onnx.FastClusteringConfig(
            num_clusters=num_speakers if num_speakers > 0 else -1,
            threshold=float(threshold),
        ),
        min_duration_on=0.35,
        min_duration_off=0.45,
    )

    if _diarizer is None:
        logger.info("Loading Speaker Diarization models (seg=%s, emb=%s) ...", seg.name, emb.name)
        _diarizer = sherpa_onnx.OfflineSpeakerDiarization(config)
        _diarization_error = None
        logger.info("Speaker Diarization engine ready!")
    else:
        _diarizer.set_config(config)

    return _diarizer


def _create_configured_stream(recognizer):
    stream = recognizer.create_stream()
    lang = os.environ.get("WIPA_ASR_LANGUAGE", "th-mix")
    stream.set_option("language", lang)
    return stream


@asynccontextmanager
async def lifespan(app: FastAPI):
    try:
        await asyncio.to_thread(get_recognizer)
    except Exception as exc:
        logger.error("Failed to preload OpenThai ASR model: %s", exc)
    try:
        await asyncio.to_thread(get_diarizer)
    except Exception as exc:
        logger.warning("Speaker Diarization preload skipped/failed: %s", exc)
    yield


app = FastAPI(title="Wipa OpenThai 2.0 ASR + Diarization Server", lifespan=lifespan)


@app.get("/health")
def health():
    files_present = MODEL_DIR.exists() and any(MODEL_DIR.glob("*.onnx"))
    ready = _recognizer is not None
    seg, emb = _resolve_diarization_models()
    diarization_ready = _diarizer is not None or (seg is not None and emb is not None)
    return {
        "status": "ok" if ready else ("error" if _load_error else "loading"),
        "ready": ready,
        "diarization_ready": diarization_ready,
        "files_present": files_present,
        "model_dir": str(MODEL_DIR),
        "diarization_dir": str(DIARIZATION_DIR),
        "sherpa_onnx_installed": sherpa_onnx is not None,
        "error": _load_error,
        "diarization_error": _diarization_error,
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


def _format_ts(seconds: float) -> str:
    total = max(0, int(seconds))
    return f"{total // 60:02d}:{total % 60:02d}"


def _diarize_and_transcribe(
    samples: np.ndarray,
    num_speakers: int,
    threshold: float,
    speaker_prefix: str,
) -> dict:
    recognizer = get_recognizer()
    diarizer = get_diarizer(num_speakers=num_speakers, threshold=threshold)

    raw_result = diarizer.process(samples)
    raw_segments = list(raw_result.sort_by_start_time())

    if not raw_segments:
        text = _decode_full_samples(recognizer, samples)
        label = f"{speaker_prefix} 1" if speaker_prefix else "Speaker 1"
        seg = {
            "speaker": label,
            "speaker_id": 1,
            "start": 0.0,
            "end": round(len(samples) / 16000.0, 2),
            "timestamp": "00:00",
            "text": text,
        }
        return {
            "diarized": False,
            "speaker_count": 1 if text else 0,
            "segments": [seg] if text else [],
            "text": f"[00:00] {label}: {text}" if text else "",
        }

    # Merge adjacent segments belonging to the same speaker with tiny pauses (< 0.8s)
    merged: list[dict] = []
    for seg in raw_segments:
        spk = int(seg.speaker)
        start = float(seg.start)
        end = float(seg.end)
        if merged and merged[-1]["raw_speaker"] == spk and (start - merged[-1]["end"]) <= 0.8:
            merged[-1]["end"] = max(merged[-1]["end"], end)
        else:
            merged.append({"raw_speaker": spk, "start": start, "end": end})

    # Re-index speakers in order of first appearance (Speaker 1, Speaker 2, ...)
    speaker_map: dict[int, int] = {}
    prefix = speaker_prefix.strip() or "Speaker"
    final_segments: list[dict] = []
    total_len = len(samples)

    for item in merged:
        pad = int(0.15 * 16000)
        s_idx = max(0, int(item["start"] * 16000) - pad)
        e_idx = min(total_len, int(item["end"] * 16000) + pad)
        if e_idx - s_idx < int(0.25 * 16000):
            continue

        slice_samples = samples[s_idx:e_idx]
        text = _decode_full_samples(recognizer, slice_samples)
        if not text:
            continue

        raw_spk = item["raw_speaker"]
        if raw_spk not in speaker_map:
            speaker_map[raw_spk] = len(speaker_map) + 1
        spk_num = speaker_map[raw_spk]
        label = f"{prefix} {spk_num}"

        # Merge again if consecutive non-empty turns belong to same speaker
        if final_segments and final_segments[-1]["speaker_id"] == spk_num and (item["start"] - final_segments[-1]["end"]) <= 1.2:
            final_segments[-1]["end"] = round(item["end"], 2)
            final_segments[-1]["text"] = (final_segments[-1]["text"] + " " + text).strip()
        else:
            final_segments.append(
                {
                    "speaker": label,
                    "speaker_id": spk_num,
                    "start": round(item["start"], 2),
                    "end": round(item["end"], 2),
                    "timestamp": _format_ts(item["start"]),
                    "text": text,
                }
            )

    full_text = "\n".join(f"[{s['timestamp']}] {s['speaker']}: {s['text']}" for s in final_segments)
    return {
        "diarized": True,
        "speaker_count": len(speaker_map),
        "segments": final_segments,
        "text": full_text,
    }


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


@app.post("/v1/transcribe_diarized")
async def transcribe_diarized(
    file: UploadFile = File(...),
    num_speakers: int = Form(-1),
    threshold: float = Form(0.5),
    speaker_prefix: str = Form("Speaker"),
):
    try:
        raw = await file.read()
        suffix = Path(file.filename or "audio.m4a").suffix or ".m4a"
        samples = await asyncio.to_thread(_decode_audio_to_float32_16k, raw, suffix)
        result = await asyncio.to_thread(
            _diarize_and_transcribe,
            samples,
            num_speakers,
            threshold,
            speaker_prefix,
        )
        logger.info(
            "POST /v1/transcribe_diarized -> %.1fs audio -> %d speakers, %d segments",
            len(samples) / 16000.0,
            result["speaker_count"],
            len(result["segments"]),
        )
        return result
    except Exception as exc:
        logger.exception("POST /v1/transcribe_diarized failed")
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
