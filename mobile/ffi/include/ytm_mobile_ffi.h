/* C ABI for the ytm-rs mobile engine.
 *
 * JSON in, JSON out. The caller owns the returned string and must release it
 * with ytm_free_string. On iOS the library is linked statically, so Dart looks
 * these symbols up with DynamicLibrary.executable().
 */

#ifndef YTM_MOBILE_FFI_H
#define YTM_MOBILE_FFI_H

#ifdef __cplusplus
extern "C" {
#endif

/* Execute one JSON-encoded request and return a JSON-encoded response. */
char *ytm_invoke(const char *request);

/* Free a string returned by ytm_invoke. NULL is allowed. */
void ytm_free_string(char *text);

#ifdef __cplusplus
}
#endif

#endif /* YTM_MOBILE_FFI_H */
