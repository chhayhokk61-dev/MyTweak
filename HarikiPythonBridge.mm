#import <Foundation/Foundation.h>
#include <mach-o/dyld.h>
#include <stdint.h>
#include <string.h>
#include <dispatch/dispatch.h>

#if __has_include("hariki_support_embedded.h")
#include "hariki_support_embedded.h"
#define HARIKI_HAS_EMBEDDED_PY 1
#else
#define HARIKI_HAS_EMBEDDED_PY 0
#endif

// Resolved CPython 2.7 functions (offsets relative to __TEXT base of client)
static int   (*Py_IsInitialized_fn)(void) = NULL;
static int   (*PyGILState_Ensure_fn)(void) = NULL;
static void  (*PyGILState_Release_fn)(int) = NULL;
static void* (*PyImport_AddModule_fn)(const char*) = NULL;
static void* (*PyModule_GetDict_fn)(void*) = NULL;
static void* (*PyRun_StringFlags_fn)(const char*, int, void*, void*, void*) = NULL;
static void  (*PyErr_Clear_fn)(void) = NULL;

// Offsets of the 7 CPython functions in this client binary (RoS 1.610637.617289)
static const uintptr_t kOffPy_IsInitialized     = 0x1d05a24;
static const uintptr_t kOffPyGILState_Ensure    = 0x1d05158;
static const uintptr_t kOffPyGILState_Release   = 0x1d051dc;
static const uintptr_t kOffPyImport_AddModule   = 0x1d05164;
static const uintptr_t kOffPyModule_GetDict     = 0x1cf17f0;
static const uintptr_t kOffPyRun_StringFlags    = 0x1c79884;
static const uintptr_t kOffPyErr_Clear          = 0x1cf8fd4;

// Expected 16-byte prologues — sanity check
static const uint8_t kMagic_Py_IsInitialized[16]   = {0xe8,0x33,0x01,0x90,0x00,0x41,0x67,0x39,0xc0,0x03,0x5f,0xd6,0xff,0x03,0x02,0xd1};
static const uint8_t kMagic_PyGILState_Ensure[16]  = {0xf4,0x4f,0xbe,0xa9,0xfd,0x7b,0x01,0xa9,0xfd,0x43,0x00,0x91,0xe8,0x33,0x01,0x90};
static const uint8_t kMagic_PyGILState_Release[16] = {0xf6,0x57,0xbd,0xa9,0xf4,0x4f,0x01,0xa9,0xfd,0x7b,0x02,0xa9,0xfd,0x83,0x00,0x91};
static const uint8_t kMagic_PyImport_AddModule[16] = {0xe8,0x33,0x01,0x90,0x00,0xa9,0x49,0xb9,0xa4,0x22,0x00,0x94,0x00,0x01,0x00,0xb4};
static const uint8_t kMagic_PyModule_GetDict[16]   = {0xf4,0x4f,0xbe,0xa9,0xfd,0x7b,0x01,0xa9,0xfd,0x43,0x00,0x91,0x08,0x3f,0x01,0xd0};
static const uint8_t kMagic_PyRun_StringFlags[16]  = {0xf4,0x4f,0xbe,0xa9,0xfd,0x7b,0x01,0xa9,0xfd,0x43,0x00,0x91,0xf3,0x03,0x00,0xaa};
static const uint8_t kMagic_PyErr_Clear[16]        = {0xf6,0x57,0xbd,0xa9,0xf4,0x4f,0x01,0xa9,0xfd,0x7b,0x02,0xa9,0xfd,0x83,0x00,0x91};

static BOOL resolve_cpython(void) {
    if (Py_IsInitialized_fn) return YES;
    uintptr_t slide = _dyld_get_image_vmaddr_slide(0);
    uintptr_t base = slide + 0x100000000ULL;
    uintptr_t a;

    struct {
        uintptr_t off;
        const uint8_t *magic;
        void **out;
        const char *name;
    } checks[] = {
        { kOffPy_IsInitialized,   kMagic_Py_IsInitialized,   (void **)&Py_IsInitialized_fn,   "Py_IsInitialized" },
        { kOffPyGILState_Ensure,  kMagic_PyGILState_Ensure,  (void **)&PyGILState_Ensure_fn,  "PyGILState_Ensure" },
        { kOffPyGILState_Release, kMagic_PyGILState_Release, (void **)&PyGILState_Release_fn, "PyGILState_Release" },
        { kOffPyImport_AddModule, kMagic_PyImport_AddModule, (void **)&PyImport_AddModule_fn, "PyImport_AddModule" },
        { kOffPyModule_GetDict,   kMagic_PyModule_GetDict,   (void **)&PyModule_GetDict_fn,   "PyModule_GetDict" },
        { kOffPyRun_StringFlags,  kMagic_PyRun_StringFlags,  (void **)&PyRun_StringFlags_fn,  "PyRun_StringFlags" },
        { kOffPyErr_Clear,        kMagic_PyErr_Clear,        (void **)&PyErr_Clear_fn,        "PyErr_Clear" },
    };

    for (size_t i = 0; i < sizeof(checks) / sizeof(checks[0]); i++) {
        a = base + checks[i].off;
        if (memcmp((const void *)a, checks[i].magic, 16) != 0) {
            NSLog(@"[hariki] prologue mismatch for %s at 0x%lx", checks[i].name, (unsigned long)a);
            Py_IsInitialized_fn = NULL;
            return NO;
        }
        *checks[i].out = (void *)a;
    }
    return YES;
}

static NSString *hariki_dir(void) {
    NSArray *paths = NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory, NSUserDomainMask, YES);
    NSString *dir = [paths.firstObject stringByAppendingPathComponent:@"hariki"];
    [[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    return dir;
}

static NSString *python_escaped_string(NSString *value) {
    NSData *jsonData = [NSJSONSerialization dataWithJSONObject:@[value ?: @""] options:0 error:nil];
    if (!jsonData) return @"''";
    NSString *jsonStr = [[NSString alloc] initWithData:jsonData encoding:NSUTF8StringEncoding];
    if (jsonStr.length < 2) return @"''";
    return [jsonStr substringWithRange:NSMakeRange(1, jsonStr.length - 2)];
}

static NSString *load_support_source(void) {
#if HARIKI_HAS_EMBEDDED_PY
    if (kHarikiSupportPyLen > 0) {
        NSString *embedded = [[NSString alloc] initWithBytes:kHarikiSupportPy
                                                      length:kHarikiSupportPyLen
                                                    encoding:NSUTF8StringEncoding];
        if (embedded.length > 0) return embedded;
    }
#endif
    NSString *dir = hariki_dir();
    NSString *sandboxed = [dir stringByAppendingPathComponent:@"hariki_support.py"];
    NSString *src = [NSString stringWithContentsOfFile:sandboxed encoding:NSUTF8StringEncoding error:nil];
    return src;
}

static NSString *build_wrapper(void) {
    NSString *src = load_support_source();
    if (!src || src.length == 0) return nil;

    NSString *escapedDir = python_escaped_string(hariki_dir());
    NSMutableString *out = [NSMutableString string];
    [out appendFormat:@"_HARIKI_DIR = %@\n", escapedDir];
    [out appendString:@"_HARIKI_SUPPORT_DIR = _HARIKI_DIR\n"];
    [out appendString:@"_HARIKI_SUPPORT_BUILD = 'jit-34306'\n"];
    [out appendString:@"import traceback\ntry:\n"];
    for (NSString *line in [src componentsSeparatedByString:@"\n"]) {
        [out appendFormat:@"    %@\n", line];
    }
    [out appendString:@"except Exception as _hariki_boot_error:\n"];
    [out appendString:@"    _hariki_boot_trace = traceback.format_exc()\n"];
    [out appendString:@"    try:\n"];
    [out appendString:@"        with open(_HARIKI_DIR + '/payload-error.txt', 'w') as _hariki_boot_log:\n"];
    [out appendString:@"            _hariki_boot_log.write(_hariki_boot_trace)\n"];
    [out appendString:@"    except Exception:\n"];
    [out appendString:@"        pass\n"];
    [out appendString:@"    raise _hariki_boot_error\n"];
    return out;
}

static void run_payload(void) {
    static BOOL ran = NO;
    if (ran) return;
    if (!resolve_cpython()) { NSLog(@"[hariki] CPython not resolved"); return; }
    if (!Py_IsInitialized_fn()) { NSLog(@"[hariki] Python not initialized"); return; }

    int gil = PyGILState_Ensure_fn();
    void *mod = PyImport_AddModule_fn("hariki_runtime_mod");
    void *dict = mod ? PyModule_GetDict_fn(mod) : NULL;
    if (!dict) {
        PyErr_Clear_fn();
        PyGILState_Release_fn(gil);
        NSLog(@"[hariki] Failed to acquire hariki_runtime_mod dict");
        return;
    }

    PyRun_StringFlags_fn(
        "import __builtin__\n"
        "__builtins__ = __builtin__.__dict__\n",
        257, dict, dict, NULL);
    PyErr_Clear_fn();

    NSString *wrapper = build_wrapper();
    if (wrapper) {
        void *res = PyRun_StringFlags_fn(wrapper.UTF8String, 257, dict, dict, NULL);
        if (!res) PyErr_Clear_fn();
        ran = YES;
    } else {
        NSLog(@"[hariki] hariki_support.py source missing");
    }
    PyGILState_Release_fn(gil);
}

static void try_run_payload(int tries);

static void try_run_payload(int tries) {
    if (resolve_cpython() && Py_IsInitialized_fn()) {
        run_payload();
        return;
    }
    if (tries < 60) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(500 * NSEC_PER_MSEC)),
                       dispatch_get_main_queue(), ^{
            try_run_payload(tries + 1);
        });
    } else {
        NSLog(@"[hariki] gave up waiting for Python after %d tries", tries);
    }
}

__attribute__((constructor))
static void hariki_init(void) {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(500 * NSEC_PER_MSEC)),
                   dispatch_get_main_queue(), ^{
        try_run_payload(0);
    });
}