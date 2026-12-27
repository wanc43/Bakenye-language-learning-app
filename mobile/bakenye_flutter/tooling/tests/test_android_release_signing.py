from __future__ import annotations

import base64
import contextlib
import importlib.util
import io
import os
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch


SCRIPT = Path(__file__).resolve().parents[1] / "configure_android_release_signing.py"
SPEC = importlib.util.spec_from_file_location("android_signing", SCRIPT)
assert SPEC and SPEC.loader
signing = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(signing)


class AndroidSigningConfiguratorTests(unittest.TestCase):
    def setUp(self) -> None:
        self.temp = tempfile.TemporaryDirectory()
        root = Path(self.temp.name)
        self.android = root / "android"
        self.app = self.android / "app"
        self.app.mkdir(parents=True)
        self.gradle = self.app / "build.gradle.kts"
        self.gradle.write_text(
            'plugins { id("com.android.application") }\n'
            "android {\n"
            "    buildTypes {\n"
            "        release {\n"
            '            signingConfig = signingConfigs.getByName("debug")\n'
            "        }\n"
            "    }\n"
            "}\n",
            encoding="utf-8",
        )
        self.properties = self.android / "key.properties"
        self.keystore = self.app / "release-keystore.jks"
        self.paths = patch.multiple(
            signing,
            ANDROID=self.android,
            APP=self.app,
            GRADLE=self.gradle,
            KEY_PROPERTIES=self.properties,
            KEYSTORE=self.keystore,
        )
        self.paths.start()
        self.env = patch.dict(os.environ, {}, clear=True)
        self.env.start()

    def tearDown(self) -> None:
        self.env.stop()
        self.paths.stop()
        self.temp.cleanup()

    def run_configurator(self) -> str:
        output = io.StringIO()
        with contextlib.redirect_stdout(output):
            signing.main()
        return output.getvalue()

    def set_secrets(self, **overrides: str) -> None:
        values = {
            "ANDROID_KEYSTORE_BASE64": base64.b64encode(b"test-keystore").decode(),
            "ANDROID_KEYSTORE_PASSWORD": "store-pass",
            "ANDROID_KEY_ALIAS": "upload",
            "ANDROID_KEY_PASSWORD": "key-pass",
        }
        values.update(overrides)
        os.environ.update(values)

    def test_missing_secrets_produce_unsigned_validation_and_remove_key_files(self) -> None:
        self.properties.write_text("stale=true", encoding="utf-8")
        self.keystore.write_bytes(b"stale")
        output = self.run_configurator()

        self.assertIn("unsigned-validation", output)
        self.assertFalse(self.properties.exists())
        self.assertFalse(self.keystore.exists())
        gradle = self.gradle.read_text(encoding="utf-8")
        self.assertIn("else null", gradle)
        self.assertNotIn('signingConfigs.getByName("debug")', gradle)

    def test_complete_secrets_write_keystore_and_properties(self) -> None:
        self.set_secrets()
        output = self.run_configurator()

        self.assertIn("signed-release", output)
        self.assertEqual(self.keystore.read_bytes(), b"test-keystore")
        properties = self.properties.read_text(encoding="utf-8")
        self.assertIn("storeFile=release-keystore.jks", properties)
        self.assertIn("keyAlias=upload", properties)
        self.assertIn("storePassword=store-pass", properties)
        self.assertIn("keyPassword=key-pass", properties)

    def test_partial_secrets_fail_closed(self) -> None:
        os.environ["ANDROID_KEY_ALIAS"] = "upload"
        with self.assertRaisesRegex(SystemExit, "Incomplete Android signing configuration"):
            signing.main()
        self.assertIn('signingConfigs.getByName("debug")', self.gradle.read_text(encoding="utf-8"))

    def test_invalid_base64_is_rejected(self) -> None:
        self.set_secrets(ANDROID_KEYSTORE_BASE64="not base64!")
        with self.assertRaisesRegex(SystemExit, "not valid base64"):
            signing.main()
        self.assertFalse(self.keystore.exists())
        self.assertFalse(self.properties.exists())

    def test_repeated_configuration_is_idempotent(self) -> None:
        self.run_configurator()
        first = self.gradle.read_text(encoding="utf-8")
        self.run_configurator()
        second = self.gradle.read_text(encoding="utf-8")
        self.assertEqual(first, second)
        self.assertEqual(second.count('create("release")'), 1)


if __name__ == "__main__":
    unittest.main()
