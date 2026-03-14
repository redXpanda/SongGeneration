import runpy
import sys
import os
import tempfile
import types
import unittest

import numpy as np


class _FakeCfg:
    sample_rate = 44100


class _FakeTensor:
    def __init__(self):
        self._array = np.zeros((2, 10), dtype=np.float32)

    def cpu(self):
        return self

    def permute(self, *dims):
        self._array = np.transpose(self._array, dims)
        return self

    def float(self):
        return self

    def numpy(self):
        return self._array


class _FakeModel:
    instances = []

    def __init__(self, *_args, **_kwargs):
        self.cfg = _FakeCfg()
        self.init_args = _args
        self.init_kwargs = _kwargs
        type(self).instances.append(self)

    def __call__(self, *_args, **_kwargs):
        return _FakeTensor()


class _FakeStandardModel(_FakeModel):
    instances = []


class _FakeLowMemModel(_FakeModel):
    instances = []


def _load_app(*argv):
    standard_module = types.ModuleType("levo_inference")
    standard_module.LeVoInference = _FakeStandardModel
    low_mem_module = types.ModuleType("levo_inference_lowmem")
    low_mem_module.LeVoInference = _FakeLowMemModel

    previous_standard_module = sys.modules.get("levo_inference")
    previous_low_mem_module = sys.modules.get("levo_inference_lowmem")
    previous_argv = sys.argv[:]

    _FakeStandardModel.instances = []
    _FakeLowMemModel.instances = []
    sys.modules["levo_inference"] = standard_module
    sys.modules["levo_inference_lowmem"] = low_mem_module
    sys.argv = ["app.py", *argv]

    try:
        return runpy.run_path("tools/gradio/app.py", run_name="__test__")
    finally:
        sys.argv = previous_argv
        if previous_standard_module is None:
            del sys.modules["levo_inference"]
        else:
            sys.modules["levo_inference"] = previous_standard_module
        if previous_low_mem_module is None:
            del sys.modules["levo_inference_lowmem"]
        else:
            sys.modules["levo_inference_lowmem"] = previous_low_mem_module


class GradioAppTests(unittest.TestCase):
    def test_demo_api_info_can_be_built(self):
        demo = _load_app("songgeneration_v2_large")["demo"]
        api_info = demo.get_api_info()

        self.assertEqual(api_info["named_endpoints"], {})
        self.assertEqual(api_info["unnamed_endpoints"], {})

    def test_default_mode_uses_standard_inference_with_flash_attention(self):
        _load_app("songgeneration_v2_large")

        self.assertEqual(len(_FakeStandardModel.instances), 1)
        self.assertEqual(len(_FakeLowMemModel.instances), 0)
        self.assertEqual(_FakeStandardModel.instances[0].init_args, ("songgeneration_v2_large",))
        self.assertEqual(
            _FakeStandardModel.instances[0].init_kwargs,
            {"use_flash_attn": True},
        )

    def test_low_mem_mode_uses_low_mem_inference_and_can_disable_flash_attention(self):
        _load_app("songgeneration_v2_large", "--low_mem", "--not_use_flash_attn")

        self.assertEqual(len(_FakeStandardModel.instances), 0)
        self.assertEqual(len(_FakeLowMemModel.instances), 1)
        self.assertEqual(_FakeLowMemModel.instances[0].init_args, ("songgeneration_v2_large",))
        self.assertEqual(
            _FakeLowMemModel.instances[0].init_kwargs,
            {"use_flash_attn": False},
        )

    def test_generate_song_persists_audio_and_metadata_files(self):
        with tempfile.TemporaryDirectory() as temp_dir:
            previous_save_dir = os.environ.get("SONGGEN_GRADIO_SAVE_DIR")
            os.environ["SONGGEN_GRADIO_SAVE_DIR"] = temp_dir
            try:
                namespace = _load_app("songgeneration_v2_large")
                generate_song = namespace["generate_song"]
                lyrics = "[intro-short]\n\n[verse]\n测试歌词\n\n[outro-short]"

                audio_path, config_json = generate_song(lyrics, description="warm pop")
            finally:
                if previous_save_dir is None:
                    del os.environ["SONGGEN_GRADIO_SAVE_DIR"]
                else:
                    os.environ["SONGGEN_GRADIO_SAVE_DIR"] = previous_save_dir

            self.assertIsInstance(audio_path, str)
            self.assertTrue(audio_path.endswith(".wav"))
            self.assertTrue(os.path.exists(audio_path))

            metadata = __import__("json").loads(config_json)
            self.assertEqual(metadata["saved_audio_path"], audio_path)
            self.assertTrue(metadata["saved_audio_path"].startswith(temp_dir))
            self.assertTrue(os.path.exists(metadata["saved_metadata_path"]))


if __name__ == "__main__":
    unittest.main()
