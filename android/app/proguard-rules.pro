# Keep ML Kit ComponentRegistrars (R8 full mode strips <init>() unless kept explicitly)
-keep class * implements com.google.firebase.components.ComponentRegistrar {
    <init>();
    public java.util.List getComponents();
}

# Keep ML Kit barcode scanning classes, subpackages, and bundled native bindings
-keep class com.google.mlkit.** { *; }
-keep class com.google.android.gms.internal.mlkit_vision_barcode.** { *; }
-keep class com.google.android.gms.internal.mlkit_vision_barcode_bundled.** { *; }
-keep class com.google.android.gms.dynamite.descriptors.com.google.mlkit.** { *; }
-keep class com.google.android.libraries.barhopper.** { *; }
-keep class com.google.photos.** { *; }

# Keep mobile_scanner plugin classes intact in release builds
-keep class dev.steenbakker.mobile_scanner.** { *; }

# Preserve CameraX provider constructors used via reflection
-keep class androidx.camera.camera2.Camera2Config$DefaultProvider {
    <init>();
    public androidx.camera.core.CameraXConfig getCameraXConfig();
}
