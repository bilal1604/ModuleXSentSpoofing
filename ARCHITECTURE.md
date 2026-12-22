# XSent Spoof module architecture

The module is split into four independent runtime lanes.  The lane is chosen
only after `sys.boot_completed=1`; early boot only publishes neutral context.

The Android API mapping is Android 9–12 (`SDK 28–32`) to `legacy` and Android
13–16 (`SDK 33–36`) to `modern`. Unknown/future SDK values use `modern`.

```text
XSent-Spoof-v1.0/
├── backends/
│   ├── xsent/legacy/   # XSent Framework + legacy Android property readers
│   ├── xsent/modern/   # XSent Framework + modern native scoped injection
│   ├── xposed/legacy/  # Companion APK API-93 entry
│   └── xposed/modern/  # Companion APK libxposed API-100+ entry
├── common/             # shared context and target-scope publication
├── runtime/            # one dispatcher; no identity logic
├── modes/              # Fast/RAM and System/native runtime policies
├── identity/           # device model, build, fingerprint, hardware identity
├── identifiers/        # Android ID, GAID, GSF ID and network identifiers
├── core/               # small shared compatibility engines only
├── telephony/          # IMEI/MEID/SIM/network engines
├── global/             # System Sync global-property policy
├── framework/          # scope/zygisk compatibility helpers
├── scripts/            # user actions: fast sync, runtime apply, recovery
└── shield/             # concealment and Play Integrity integration
```

The companion APK remains the owner of hook implementations:

- `XSentLegacyEntry` is the API-93 legacy Xposed path.
- `XSentModernEntry` is the libxposed API-100+ path.
- `XSentStandaloneEntry` is the XSent Framework native path.

Naming rule:

- `identity/` answers “perangkat apa yang terlihat?”: model, brand, build,
  fingerprint, bootloader and safe hardware labels.
- `identifiers/` answers “ID unik apa yang dipakai aplikasi?”: Android ID,
  GAID, GSF ID, Wi-Fi and Bluetooth identifiers.
- `telephony/` remains separate because IMEI/MEID/SIM values are modem-facing
  and require their own post-boot safety policy.

The shell module selects exactly one backend/API/mode entry point. Each
backend folder owns its `fast.sh` and `system.sh`; those adapters call the
shared mode mechanics only after setting the correct ownership contract. It
does not run both Xposed and XSent hooks in the same process.
