#pragma once

// jni 0.14.2 uses GCC's attribute spelling for JNIEXPORT. The package is also
// registered as a Windows FFI plugin by sentry_flutter, so translate that one
// spelling for the MSVC build without changing Android or Unix targets.
#if defined(_MSC_VER) && !defined(__attribute__)
#define __attribute__(value) __declspec(dllexport)
#endif
