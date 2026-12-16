-keep class com.sun.mail.** { *; }
-keep class javax.mail.** { *; }
-keep class javax.activation.** { *; }
-keep class com.sun.activation.** { *; }
-dontwarn java.awt.**
-dontwarn javax.imageio.**
-dontwarn org.xml.sax.**

# Room creates this implementation reflectively during WorkManager startup.
-keep class androidx.work.impl.WorkDatabase_Impl { *; }
-keep class app.ag5.life.ApplicationWorker { public <init>(android.content.Context, androidx.work.WorkerParameters); }

-keep class app.ag5.life.BackupWorker { public <init>(android.content.Context, androidx.work.WorkerParameters); }
