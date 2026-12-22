#define _POSIX_C_SOURCE 200809L
#include <time.h>
#include <caml/mlvalues.h>
#include <caml/memory.h>
#include <caml/alloc.h>
#include <caml/fail.h>

CAMLprim value first_result_monotonic(value unit)
{
  CAMLparam1(unit);
  struct timespec ts;
  if (clock_gettime(CLOCK_MONOTONIC, &ts) != 0)
    caml_failwith("clock_gettime(CLOCK_MONOTONIC) failed");
  CAMLreturn(caml_copy_double((double)ts.tv_sec + (double)ts.tv_nsec / 1000000000.0));
}
