# Release checks

Keep `pubspec.yaml`, the installation constraints in [English](../README.md)
and [Chinese](../README.zh-CN.md), the newest CHANGELOG entry and the
example's path dependency lock version in sync. Choose versions
using [Semantic Versioning 2.0.0](https://semver.org/spec/v2.0.0.html): features
that preserve the published API increment MINOR; fixes increment PATCH;
incompatible public API changes increment MAJOR. Compare against the actual
[published versions](https://pub.dev/packages/flutter_lyric/versions).

Use Flutter 3.44.9 for the package and [Studio](../example/README.md#run-and-test)
checks below to match CI. CI also tests the library in isolation on
Flutter 3.10.0 / Dart 3.0.0 to verify the library minimum independently of
Studio's newer dependencies.

```sh
flutter pub get --no-example
flutter analyze --no-pub lib test
flutter test --no-pub
cd example
flutter pub get
flutter analyze --no-pub
flutter test --no-pub
cd ..
```

For an Android ARM64 smoke test, run the following from `example/`.
Allow Flutter to refresh plugin registration for the release build.
With Flutter 3.44.9, passing `--no-pub` after a development `pub get` can
leave the test-only `integration_test` plugin in the Android registrant.

```sh
flutter build apk --release --target-platform=android-arm64
```

After committing the release changes, score a clean copy because pana can
modify its input. Keep API documentation generation enabled; disabling it
omits documentation coverage points from the reported maximum.

```sh
dart pub global activate pana
release_dir=$(mktemp -d)
git archive HEAD | tar -x -C "$release_dir"
dart pub global run pana --exit-code-threshold 0 "$release_dir"
cd "$release_dir"
flutter pub publish --dry-run
```

The [pub.dev scoring guide](https://pub.dev/help/scoring) describes the current
criteria. Require full points in every category, including API documentation,
static analysis, platform/toolchain support and current dependencies. A local
report checks release readiness; pub.dev runs its own analysis after upload.
`.pubignore` excludes local SDK/editor configuration and generated files.

Publish only as part of the actual release. Then create an
[annotated Git tag](https://git-scm.com/docs/git-tag) matching the uploaded
version, for example `git tag -a v5.0.0 -m "v5.0.0"`. Release preparation and
ordinary commits do not create tags. Commit messages follow
[Conventional Commits 1.0.0](https://www.conventionalcommits.org/en/v1.0.0/).
