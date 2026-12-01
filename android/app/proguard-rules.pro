# Release build (R8): keep what the QR scanner loads at run time.
# After the AGP 9 update every scanner in the release app showed
# "An unexpected error occurred." (debug builds are not shrunk).

# mobile_scanner (Flutter plugin) and the ML Kit barcode scanner
-keep class dev.steenbakker.mobile_scanner.** { *; }
-keep class com.google.mlkit.** { *; }
-keep class com.google.android.gms.internal.mlkit_vision_barcode.** { *; }
-keep class com.google.android.gms.internal.mlkit_vision_barcode_bundled.** { *; }
-keep class com.google.android.gms.internal.mlkit_vision_common.** { *; }
-keep class com.google.android.odml.** { *; }

# CameraX (mobile_scanner and camera_android_camerax)
-keep class androidx.camera.** { *; }

-dontwarn com.google.mlkit.**
-dontwarn com.google.android.gms.internal.mlkit_**
-dontwarn androidx.camera.**
