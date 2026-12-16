"""Tests of the embedded session lifecycle without Metal or a model download."""
import asyncio
import sys
import threading
import unittest
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import AsyncMock, patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "Resources"))
import wlk_desktop  # noqa: E402


class DesktopStreamTest(unittest.IsolatedAsyncioTestCase):
    async def asyncSetUp(self):
        self.received = []
        self.eof = asyncio.Event()
        self.messages = []

        async def process(pcm):
            self.received.append(pcm)
            if not pcm:
                self.eof.set()

        async def results():
            await self.eof.wait()
            yield SimpleNamespace(error="", to_dict=lambda: {"buffer_transcription": "Æ Ø Å"})

        self.processor = SimpleNamespace(
            process_audio=process,
            create_tasks=AsyncMock(return_value=results()),
            cleanup=AsyncMock(),
        )

    async def test_drain(self):
        poll = iter([None, b"first", b"last", b""]).__next__
        await asyncio.wait_for(wlk_desktop.stream(self.processor, poll, self.messages.append), 2)
        self.assertEqual(self.received, [b"first", b"last", b""])
        self.assertEqual(self.messages[0]["type"], "config")
        self.assertEqual(self.messages[1]["buffer_transcription"], "Æ Ø Å")
        self.assertEqual(self.messages[2]["type"], "ready_to_stop")
        self.processor.cleanup.assert_awaited_once()

    async def test_overload_cancels_consumer(self):
        def overflow():
            raise BufferError("queue full")

        with self.assertRaises(BufferError):
            await wlk_desktop.stream(self.processor, overflow, self.messages.append)
        self.processor.cleanup.assert_awaited_once()
        self.assertEqual(len(self.messages), 1)

    async def test_processing_failure_cancels_idle_input(self):
        async def failed():
            yield SimpleNamespace(error="decoder failed")

        self.processor.create_tasks.return_value = failed()
        with self.assertRaisesRegex(RuntimeError, "decoder failed"):
            await asyncio.wait_for(wlk_desktop.stream(self.processor, lambda: None, self.messages.append), 2)
        self.processor.cleanup.assert_awaited_once()


class WorkerTest(unittest.TestCase):
    def test_load_and_decode_share_a_worker_across_sessions(self):
        threads = []

        def track(*args):
            threads.append(threading.get_ident())

        async def stream(*args):
            await asyncio.to_thread(track)

        fake = SimpleNamespace(AudioProcessor=lambda **kwargs: object())
        with (
            patch.dict(sys.modules, {"whisperlivekit": fake}),
            patch.object(wlk_desktop, "engine_for", track),
            patch.object(wlk_desktop, "stream", stream),
            patch.object(wlk_desktop, "_runner", None),
        ):
            try:
                for _ in range(2):
                    wlk_desktop.run("{}", None, self.fail)
            finally:
                wlk_desktop._runner.close()
        self.assertEqual(len(threads), 4)
        self.assertEqual(len(set(threads)), 1)
        self.assertNotEqual(threads[0], threading.get_ident())


if __name__ == "__main__":
    unittest.main()
