#import <Foundation/Foundation.h>
#import <stdint.h>
#import <string.h>
#import <stdlib.h>
#import <unistd.h>
#import <mach/mach.h>

#import "krw.h"

// Minimal shim of the libjailbreak surface used by the RemoteCall code.  The
// spelling of ksymbol()/koffsetof()/ksizeof() matches libjailbreak so the
// ported code is unchanged.
//
// Two exact-build legacy RemoteCall layouts are populated by rc_compat_init():
//   * iPhone12,8 / iOS 27.2.1 (24B156)  - the original live-verified layout
//     (XNU 13432.42.3~28, A13).
//   * iPhone15,4 / iOS 27.0.1 (24A446)  - candidate static layout for A16
//     (XNU 13432.2.10~2), derived from the exact kernelcache and the
//     lara/ios-offsets-db iPhone15,4 24A446 profile.  NOT runtime validated.
// Every member below is read through the macros at the bottom of this file,
// so remotecall.m is build-agnostic.
typedef struct { uint64_t allproc; } rc_symbols_t;

typedef struct {
    struct { uint64_t pid, name, struct_size; } proc;
    struct { uint64_t itk_space, map, threads, exc_guard, struct_size; } task;
    struct { uint64_t pmap; } vm_map;
    struct { uint64_t ttep; } pmap;
    struct { uint64_t table; } ipc_space;
    struct { uint64_t object, struct_size; } ipc_entry;
    struct { uint64_t kobject; } ipc_port;
    struct {
        uint64_t chain;         // thread.task_threads.next
        uint64_t t_tro;         // thread.t_tro
        uint64_t mutex_data;    // thread mutex lock word (thread.mutex.lck_mtx.data)
        uint64_t ctid;          // thread.ctid
        uint64_t ast;           // thread.ast (low 32 bits of the qword at ast-4 holds ipc_active)
        uint64_t saved_state;   // thread.machine.contextData (arm_saved_state64 *)
        uint64_t machine_flags; // thread.machine.flags (DISABLE_USER_JOP bit 0)
        uint64_t options;       // thread.options (TH_IN_MACH_EXCEPTION)
        uint64_t cpu_data_p;    // thread.machine.cpuDatap
        uint64_t kstackptr;     // thread.machine.kstackptr
        uint64_t exc_osreason;  // thread.mach_exc_info.os_reason
        uint64_t exc_type;      // thread.mach_exc_info.exception_type
        uint64_t exc_code;      // thread.mach_exc_info.code
        uint64_t exc_subcode;   // thread.mach_exc_info.subcode
    } thread;
    struct { uint64_t active_thread, pending_ast; } cpu;
    struct { uint64_t proc, task, exc_actions; } tro;
    uint64_t lr_after_mtx_lock; // static return address after lck_mtx_lock in
                                // thread_set_exception_ports_internal (slide added at use)
} rc_structs_t;

typedef struct { uint64_t slide; } rc_constants_t;

typedef struct {
    rc_constants_t kernelConstant;
    rc_symbols_t kernelSymbol;
    rc_structs_t kernelStruct;
} rc_system_info_t;

extern rc_system_info_t gSystemInfo;

void rc_compat_init(uint64_t slide);

int kreadbuf(uint64_t va, void *out, size_t len);
uint64_t kread64(uint64_t va);
uint32_t kread32(uint64_t va);
uint8_t kread8(uint64_t va);
uint16_t kread16(uint64_t va);
uint64_t kread_ptr(uint64_t va);
uint64_t kread_smrptr(uint64_t va);
uint64_t kvtophys(uint64_t va);

uint64_t proc_self(void);
uint64_t proc_task(uint64_t proc);
uint64_t task_self(void);
uint64_t task_get_ipc_port_object(uint64_t task, mach_port_t port);
uint64_t task_get_ipc_port_kobject(uint64_t task, mach_port_t port);

void jbinfo_initialize_boot_constants(void);
void libjailbreak_translation_init(void);

#define kconstant(name) (gSystemInfo.kernelConstant.name)
#define ksymbol(name) \
    (gSystemInfo.kernelSymbol.name ? \
        (gSystemInfo.kernelConstant.slide + gSystemInfo.kernelSymbol.name) : 0)
#define koffsetof(structname, member) (gSystemInfo.kernelStruct.structname.member)
#define ksizeof(structname) (gSystemInfo.kernelStruct.structname.struct_size)
