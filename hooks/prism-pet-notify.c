/*
 * prism-pet-notify.c (v7.1 Depth-Safe Zero-Heap Edition)
 * Ultra-fast (<0.3ms) fire-and-forget Antigravity official hook notifier.
 * Parses ONLY top-level (depth == 1) JSON keys (and `toolCall.name` at depth == 2)
 * so tool outputs containing `"error": "..."` literals in source code NEVER trigger false error alerts!
 */

#include <arpa/inet.h>
#include <netinet/in.h>
#include <stdbool.h>
#include <stdio.h>
#include <string.h>
#include <sys/socket.h>
#include <unistd.h>

#define MAX_STDIN_BYTES 65536
#define PET_UDP_PORT 47831

static char g_input[MAX_STDIN_BYTES + 1];

static const char *skip_ws(const char *p) {
    while (*p == ' ' || *p == '\t' || *p == '\r' || *p == '\n') p++;
    return p;
}

static const char *skip_json_string(const char *p) {
    if (*p != '"') return p;
    p++;
    while (*p) {
        if (*p == '\\' && p[1]) {
            p += 2;
            continue;
        }
        if (*p == '"') {
            return p + 1;
        }
        p++;
    }
    return p;
}

/* Finds the value pointer for an exact object key at brace/bracket `depth == 1` starting from `{...}` at `obj`. */
static const char *find_top_level_value(const char *obj, const char *want_key) {
    const char *p = skip_ws(obj);
    if (*p != '{') return NULL;
    size_t want_len = strlen(want_key);
    int depth = 0;

    while (*p) {
        char c = *p;
        if (c == '"') {
            if (depth == 1) {
                const char *k_start = p + 1;
                const char *after_str = skip_json_string(p);
                size_t raw_len = (after_str > k_start && after_str[-1] == '"')
                    ? (size_t)((after_str - 1) - k_start)
                    : 0;
                const char *colon = skip_ws(after_str);
                if (*colon == ':') {
                    const char *val = skip_ws(colon + 1);
                    if (raw_len == want_len && memcmp(k_start, want_key, want_len) == 0) {
                        return val;
                    }
                    p = val;
                    continue;
                }
                p = after_str;
                continue;
            } else {
                p = skip_json_string(p);
                continue;
            }
        }
        if (c == '{' || c == '[') {
            depth++;
        } else if (c == '}' || c == ']') {
            depth--;
            if (depth <= 0) break;
        }
        p++;
    }
    return NULL;
}

static bool decode_safe_json_string(const char *val, char *out, size_t out_sz) {
    if (!val || *val != '"' || out_sz == 0) return false;
    const char *p = val + 1;
    size_t i = 0;
    while (*p && *p != '"' && i + 1 < out_sz) {
        if (*p == '\\' && p[1]) {
            p++;
            char esc = *p;
            if (esc == 'n' || esc == 'r' || esc == 't') {
                out[i++] = ' ';
            } else if ((unsigned char)esc >= 0x20 && esc != '"' && esc != '\\') {
                out[i++] = esc;
            }
            p++;
            continue;
        }
        unsigned char c = (unsigned char)*p;
        if (c >= 0x20 && c != '"' && c != '\\') {
            out[i++] = (char)c;
        }
        p++;
    }
    out[i] = '\0';
    return i > 0;
}

static bool extract_top_string(const char *obj, const char *key, char *out, size_t out_sz) {
    const char *val = find_top_level_value(obj, key);
    return decode_safe_json_string(val, out, out_sz);
}

static bool has_top_level_error(const char *obj) {
    const char *val = find_top_level_value(obj, "error");
    if (!val) return false;
    if (strncmp(val, "null", 4) == 0 || strncmp(val, "false", 5) == 0) return false;
    if (val[0] == '"' && val[1] == '"') return false;
    return true;
}

static bool extract_tool_name(const char *obj, char *out, size_t out_sz) {
    const char *tc = find_top_level_value(obj, "toolCall");
    if (tc && *tc == '{') {
        if (extract_top_string(tc, "name", out, out_sz)) return true;
    }
    if (extract_top_string(obj, "toolName", out, out_sz)) return true;
    if (extract_top_string(obj, "tool_name", out, out_sz)) return true;
    return false;
}

int main(void) {
    size_t total = 0;
    while (total < MAX_STDIN_BYTES) {
        ssize_t n = read(STDIN_FILENO, g_input + total, MAX_STDIN_BYTES - total);
        if (n <= 0) break;
        total += (size_t)n;
    }
    g_input[total] = '\0';

    char event_name[64] = {0};
    char tool_name[96] = {0};
    char reason[64] = {0};
    char conv_id[96] = {0};
    char transcript[768] = {0};

    if (extract_top_string(g_input, "hookEventName", event_name, sizeof(event_name))) {
        bool has_tool = extract_tool_name(g_input, tool_name, sizeof(tool_name));
        bool has_err = has_top_level_error(g_input);
        bool has_reason = extract_top_string(g_input, "terminationReason", reason, sizeof(reason));
        bool has_cid = extract_top_string(g_input, "conversationId", conv_id, sizeof(conv_id));
        bool has_tp = extract_top_string(g_input, "transcriptPath", transcript, sizeof(transcript));

        char payload[1600];
        int len = snprintf(
            payload,
            sizeof(payload),
            "{\"event\":\"%s\"%s%s%s,\"hasError\":%s%s%s%s%s%s%s%s%s%s}",
            event_name,
            has_tool ? ",\"tool\":\"" : "",
            has_tool ? tool_name : "",
            has_tool ? "\"" : "",
            has_err ? "true" : "false",
            has_reason ? ",\"reason\":\"" : "",
            has_reason ? reason : "",
            has_reason ? "\"" : "",
            has_cid ? ",\"conversationId\":\"" : "",
            has_cid ? conv_id : "",
            has_cid ? "\"" : "",
            has_tp ? ",\"transcriptPath\":\"" : "",
            has_tp ? transcript : "",
            has_tp ? "\"" : ""
        );

        if (len > 0 && len < (int)sizeof(payload)) {
            int fd = socket(AF_INET, SOCK_DGRAM, 0);
            if (fd >= 0) {
                struct sockaddr_in addr;
                memset(&addr, 0, sizeof(addr));
                addr.sin_family = AF_INET;
                addr.sin_port = htons(PET_UDP_PORT);
                addr.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
                (void)sendto(fd, payload, (size_t)len, MSG_DONTWAIT, (struct sockaddr *)&addr, sizeof(addr));
                close(fd);
            }
        }
    }

    fputs("{}\n", stdout);
    fflush(stdout);
    return 0;
}
