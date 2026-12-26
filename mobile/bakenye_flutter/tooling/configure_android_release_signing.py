#!/usr/bin/env python3
"""Configure Android release signing without ever committing signing material.

When all four ANDROID_* secrets are present, configure the generated Flutter
Android project to sign with the supplied upload keystore. When they are absent,
explicitly remove Flutter's generated debug-key release signing and produce
unsigned validation artifacts instead. Partial configuration is an error.
"""
from __future__ import annotations

import base64
import os
import re
from pathlib import Path

ANDROID = Path("android")
APP = ANDROID / "app"
GRADLE = APP / "build.gradle.kts"
KEY_PROPERTIES = ANDROID / "key.properties"
KEYSTORE = APP / "release-keystore.jks"

SECRET_NAMES = (
    "ANDROID_KEYSTORE_BASE64",
    "ANDROID_KEYSTORE_PASSWORD",
    "ANDROID_KEY_ALIAS",
    "ANDROID_KEY_PASSWORD",
)


def output_mode(mode: str) -> None:
    github_output = os.environ.get("GITHUB_OUTPUT")
    if github_output:
        with open(github_output, "a", encoding="utf-8") as output:
            output.write(f"mode={mode}\n")
    print(f"Android release signing mode: {mode}")


def escape_property(value: str) -> str:
    return (
        value.replace("\\", "\\\\")
        .replace(":", "\\:")
        .replace("=", "\\=")
        .replace("\n", "")
        .replace("\r", "")
    )


def configure_gradle() -> None:
    if not GRADLE.is_file():
        raise SystemExit(f"Generated Gradle file not found: {GRADLE}")

    source = GRADLE.read_text(encoding="utf-8")
    debug_release_line = 'signingConfig = signingConfigs.getByName("debug")'
    safe_release_line = (
        'signingConfig = if (keystorePropertiesFile.exists()) '
        'signingConfigs.getByName("release") else null'
    )

    if debug_release_line in source:
        source = source.replace(debug_release_line, safe_release_line, 1)
    elif safe_release_line not in source:
        raise SystemExit(
            "Unexpected Flutter Gradle template: refusing to leave an "
            "unreviewed release signing configuration in place."
        )

    imports = "import java.io.FileInputStream\nimport java.util.Properties\n\n"
    if "val keystorePropertiesFile = rootProject.file(\"key.properties\")" not in source:
        source = imports + source
        properties_block = (
            'val keystoreProperties = Properties()\n'
            'val keystorePropertiesFile = rootProject.file("key.properties")\n'
            'if (keystorePropertiesFile.exists()) {\n'
            '    keystoreProperties.load(FileInputStream(keystorePropertiesFile))\n'
            '}\n\n'
        )
        source = source.replace("android {", properties_block + "android {", 1)

    signing_block = (
        '    signingConfigs {\n'
        '        create("release") {\n'
        '            keyAlias = keystoreProperties["keyAlias"] as String?\n'
        '            keyPassword = keystoreProperties["keyPassword"] as String?\n'
        '            storeFile = keystoreProperties["storeFile"]?.let { file(it as String) }\n'
        '            storePassword = keystoreProperties["storePassword"] as String?\n'
        '        }\n'
        '    }\n\n'
    )
    if 'create("release")' not in source:
        if "    buildTypes {" not in source:
            raise SystemExit("Could not locate Android buildTypes block.")
        source = source.replace("    buildTypes {", signing_block + "    buildTypes {", 1)

    if debug_release_line in source:
        raise SystemExit("Debug signing remains configured for release builds.")
    GRADLE.write_text(source, encoding="utf-8")


def main() -> None:
    values = {name: os.environ.get(name, "").strip() for name in SECRET_NAMES}
    configured = [bool(value) for value in values.values()]

    if any(configured) and not all(configured):
        missing = [name for name, value in values.items() if not value]
        raise SystemExit(
            "Incomplete Android signing configuration. Missing: "
            + ", ".join(missing)
        )

    configure_gradle()

    if all(configured):
        encoded = re.sub(r"\s+", "", values["ANDROID_KEYSTORE_BASE64"])
        try:
            keystore_bytes = base64.b64decode(encoded, validate=True)
        except (ValueError, base64.binascii.Error) as error:
            raise SystemExit("ANDROID_KEYSTORE_BASE64 is not valid base64.") from error
        if not keystore_bytes:
            raise SystemExit("The decoded Android keystore is empty.")

        APP.mkdir(parents=True, exist_ok=True)
        KEY_PROPERTIES.write_text(
            "\n".join(
                (
                    "storeFile=release-keystore.jks",
                    "storePassword=" + escape_property(values["ANDROID_KEYSTORE_PASSWORD"]),
                    "keyAlias=" + escape_property(values["ANDROID_KEY_ALIAS"]),
                    "keyPassword=" + escape_property(values["ANDROID_KEY_PASSWORD"]),
                    "",
                )
            ),
            encoding="utf-8",
        )
        KEYSTORE.write_bytes(keystore_bytes)
        output_mode("signed-release")
    else:
        KEY_PROPERTIES.unlink(missing_ok=True)
        KEYSTORE.unlink(missing_ok=True)
        output_mode("unsigned-validation")


if __name__ == "__main__":
    main()
