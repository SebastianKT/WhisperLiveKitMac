"""In-process adapter for the native macOS client. No HTTP or WebSocket server."""

import asyncio
import json
import os
import traceback
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

os.environ.setdefault("HF_HUB_DISABLE_TELEMETRY", "1")
os.environ.setdefault("TOKENIZERS_PARALLELISM", "false")

_engine = None
_runner = None


def engine_for(options):
    from whisperlivekit import TranscriptionEngine, WhisperLiveKitConfig

    global _engine
    config = WhisperLiveKitConfig(
        backend="mlx-whisper",
        backend_policy="localagreement",
        model_size=options["model"],
        model_dir=str(Path(__file__).with_name("whisper_base")) if options["model"] == "base" else None,
        lan=options["language"],
        pcm_input=True,
        warmup_file="",
    )
    if _engine is None or _engine.config != config:
        _engine = None
        _engine = TranscriptionEngine.independent(config)
    return _engine


async def stream(processor, poll, emit):
    async def feed():
        while True:
            pcm = poll()
            if pcm is None:
                await asyncio.sleep(0.01)
                continue
            await processor.process_audio(pcm)
            if not pcm:
                return
            await asyncio.sleep(0)

    feeder = None
    try:
        results = await processor.create_tasks()
        emit({"type": "config", "useAudioWorklet": True, "mode": "full"})
        feeder = asyncio.create_task(feed())

        async def forward():
            async for update in results:
                if update.error:
                    raise RuntimeError(update.error)
                emit(update.to_dict())

        consumer = asyncio.create_task(forward())
        done, _ = await asyncio.wait([feeder, consumer], return_when=asyncio.FIRST_COMPLETED)
        if feeder in done:
            await feeder
        await consumer
    finally:
        if feeder is not None:
            feeder.cancel()
            consumer.cancel()
            await asyncio.gather(feeder, consumer, return_exceptions=True)
        await processor.cleanup()
    emit({"type": "ready_to_stop"})


async def session(options, poll, emit):
    # MLX streams are thread-local. Load weights on the same persistent
    # executor thread as AudioProcessor's asyncio.to_thread decode calls.
    engine = await asyncio.to_thread(engine_for, options)
    from whisperlivekit import AudioProcessor

    processor = AudioProcessor(transcription_engine=engine, mode="full")
    await stream(processor, poll, emit)


def run(options, poll, publish):
    def emit(message):
        publish(json.dumps(message, ensure_ascii=False))

    try:
        global _runner
        if _runner is None:
            _runner = asyncio.Runner()
            _runner.get_loop().set_default_executor(ThreadPoolExecutor(max_workers=1, thread_name_prefix="MLX"))
        _runner.run(session(json.loads(options), poll, emit))
    except Exception as exc:
        traceback.print_exc()
        emit({"type": "error", "error": str(exc) or type(exc).__name__})
