# Keep classes that release-build shrinking (R8) would otherwise remove.

# WorkManager / Room (pulled in by the ads SDK): their database is created by
# reflection, so R8 can't see it's used. Without these the app crashes at start.
-keep class androidx.work.** { *; }
-keep class * extends androidx.room.RoomDatabase { <init>(); }
-keep class androidx.room.** { *; }
-dontwarn androidx.room.paging.**

# Google Mobile Ads and User Messaging Platform
-keep class com.google.android.gms.ads.** { *; }
-keep class com.google.android.ump.** { *; }

# Notifications plugin uses Gson with reflection
-keep class com.dexterous.** { *; }
-keep class com.google.gson.** { *; }
-keepattributes Signature
-keepattributes *Annotation*
