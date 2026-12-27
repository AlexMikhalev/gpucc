#ifndef _GPUCC_STDATOMIC_H
#define _GPUCC_STDATOMIC_H

#include <stddef.h>
#include <stdint.h>
#include <stdbool.h>

#define _Atomic

typedef enum {
    memory_order_relaxed = 0,
    memory_order_consume = 1,
    memory_order_acquire = 2,
    memory_order_release = 3,
    memory_order_acq_rel = 4,
    memory_order_seq_cst = 5
} memory_order;

typedef _Bool              atomic_bool;
typedef char               atomic_char;
typedef signed char        atomic_schar;
typedef unsigned char      atomic_uchar;
typedef short              atomic_short;
typedef unsigned short     atomic_ushort;
typedef int                atomic_int;
typedef unsigned int       atomic_uint;
typedef long               atomic_long;
typedef unsigned long      atomic_ulong;
typedef long long          atomic_llong;
typedef unsigned long long atomic_ullong;
typedef size_t             atomic_size_t;
typedef ptrdiff_t          atomic_ptrdiff_t;
typedef intptr_t           atomic_intptr_t;
typedef uintptr_t          atomic_uintptr_t;
typedef int_least32_t      atomic_int_least32_t;
typedef uint_least32_t     atomic_uint_least32_t;
typedef int_least64_t      atomic_int_least64_t;
typedef uint_least64_t     atomic_uint_least64_t;
typedef int_fast32_t       atomic_int_fast32_t;
typedef uint_fast32_t      atomic_uint_fast32_t;
typedef int_fast64_t       atomic_int_fast64_t;
typedef uint_fast64_t      atomic_uint_fast64_t;
typedef intmax_t           atomic_intmax_t;
typedef uintmax_t          atomic_uintmax_t;

typedef struct { unsigned char __flag; } atomic_flag;
#define ATOMIC_FLAG_INIT { 0 }
#define ATOMIC_VAR_INIT(val) (val)
#define atomic_init(obj, val) (*(obj) = (val))

#define atomic_load_explicit(obj, order) (*(obj))
#define atomic_load(obj) (*(obj))
#define atomic_store_explicit(obj, val, order) (*(obj) = (val))
#define atomic_store(obj, val) (*(obj) = (val))

#define atomic_exchange_explicit(obj, val, order) ({ __typeof__(*(obj)) __old = *(obj); *(obj) = (val); __old; })
#define atomic_exchange(obj, val) atomic_exchange_explicit(obj, val, memory_order_seq_cst)

#define atomic_fetch_add_explicit(obj, arg, order) ({ __typeof__(*(obj)) __old = *(obj); *(obj) += (arg); __old; })
#define atomic_fetch_add(obj, arg) atomic_fetch_add_explicit(obj, arg, memory_order_seq_cst)
#define atomic_fetch_sub_explicit(obj, arg, order) ({ __typeof__(*(obj)) __old = *(obj); *(obj) -= (arg); __old; })
#define atomic_fetch_sub(obj, arg) atomic_fetch_sub_explicit(obj, arg, memory_order_seq_cst)
#define atomic_fetch_or_explicit(obj, arg, order)  ({ __typeof__(*(obj)) __old = *(obj); *(obj) |= (arg); __old; })
#define atomic_fetch_or(obj, arg)  atomic_fetch_or_explicit(obj, arg, memory_order_seq_cst)
#define atomic_fetch_and_explicit(obj, arg, order) ({ __typeof__(*(obj)) __old = *(obj); *(obj) &= (arg); __old; })
#define atomic_fetch_and(obj, arg) atomic_fetch_and_explicit(obj, arg, memory_order_seq_cst)
#define atomic_fetch_xor_explicit(obj, arg, order) ({ __typeof__(*(obj)) __old = *(obj); *(obj) ^= (arg); __old; })
#define atomic_fetch_xor(obj, arg) atomic_fetch_xor_explicit(obj, arg, memory_order_seq_cst)

#define atomic_compare_exchange_strong_explicit(obj, exp, des, s, f) \
    ({ int __ok = (*(obj) == *(exp)); if (__ok) *(obj) = (des); else *(exp) = *(obj); __ok; })
#define atomic_compare_exchange_strong(obj, exp, des) \
    atomic_compare_exchange_strong_explicit(obj, exp, des, memory_order_seq_cst, memory_order_seq_cst)
#define atomic_compare_exchange_weak_explicit(obj, exp, des, s, f) \
    atomic_compare_exchange_strong_explicit(obj, exp, des, s, f)
#define atomic_compare_exchange_weak(obj, exp, des) \
    atomic_compare_exchange_strong(obj, exp, des)

#define atomic_thread_fence(order) ((void)0)
#define atomic_signal_fence(order) ((void)0)
#define atomic_flag_test_and_set_explicit(obj, order) ({ unsigned char __o = (obj)->__flag; (obj)->__flag = 1; __o; })
#define atomic_flag_test_and_set(obj) atomic_flag_test_and_set_explicit(obj, memory_order_seq_cst)
#define atomic_flag_clear_explicit(obj, order) ((void)((obj)->__flag = 0))
#define atomic_flag_clear(obj) atomic_flag_clear_explicit(obj, memory_order_seq_cst)

#endif
