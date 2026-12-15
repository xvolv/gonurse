# The text reader (google_mlkit_text_recognition, used to read the Telebirr
# receipt screenshot) refers to the Chinese, Devanagari, Japanese and Korean
# readers too. Only the Latin one is included, so the others are missing on
# purpose.
-dontwarn com.google.mlkit.vision.text.chinese.**
-dontwarn com.google.mlkit.vision.text.devanagari.**
-dontwarn com.google.mlkit.vision.text.japanese.**
-dontwarn com.google.mlkit.vision.text.korean.**
