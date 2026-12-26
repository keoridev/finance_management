# The native code of Tesseract looks these up by name.
-keep class com.googlecode.tesseract.android.** { *; }
-keep class com.googlecode.leptonica.android.** { *; }
# PDFBox: pictures in JPEG 2000 are not needed, the classes that open protected
# files are created by name.
-dontwarn com.gemalto.jp2.**
-keep class com.tom_roush.pdfbox.pdmodel.encryption.** { *; }
