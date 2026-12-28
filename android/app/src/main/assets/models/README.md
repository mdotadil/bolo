# AI model in the Android build

Put `Qwen3-0.6B.litertlm` in this folder before `flutter build apk` and the
app carries the model: a parent who picks AI gets it copied from the app,
with no download. Without the file the app downloads it from Hugging Face.

The file is not in git (614 MB). Its SHA-256 must be
`c5f39b4191926786c3e6668b62af4d6eb15248dfc7a5348252a9b406f33f2108`
(`aiModelSha256` in `lib/services/edge_ai_fill_model.dart`); the app checks it
after the copy. The name is also in the two backup rule files in `res/xml/`.
