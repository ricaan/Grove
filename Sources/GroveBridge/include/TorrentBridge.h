#ifndef GROVE_TORRENT_BRIDGE_H
#define GROVE_TORRENT_BRIDGE_H

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct GroveSession GroveSession;

typedef struct GroveEngineSettings {
    int32_t listen_port;
    bool enable_dht;
    bool enable_pex;
    bool enable_lpd;
    bool enable_upnp;
    int32_t encryption_mode; // 0 = enabled, 1 = forced, 2 = disabled
    int32_t download_limit_kbps; // 0 = unlimited
    int32_t upload_limit_kbps;   // 0 = unlimited
    int32_t max_active_downloads;
    int32_t max_active_seeds;
    int32_t max_active_torrents;
    int32_t proxy_type; // 0 = none, 1 = socks5, 2 = socks5_pw, 3 = http, 4 = http_pw
    const char* proxy_host;
    int32_t proxy_port;
    const char* proxy_username;
    const char* proxy_password;
    const char* bound_interface; // NULL or "" or "Any" for default
    bool fail_closed; // if true and bound_interface is down, pause session & block traffic
} GroveEngineSettings;

GroveSession* grove_session_create(
    const char* state_dir,
    int32_t listen_port,
    char* err_buf,
    size_t err_len
);

void grove_session_destroy(GroveSession* session);
void grove_session_request_resume_data(GroveSession* session);
void grove_session_save_state(GroveSession* session, const char* state_dir);

bool grove_session_apply_settings(
    GroveSession* session,
    const GroveEngineSettings* settings,
    char* err_buf,
    size_t err_len
);

bool grove_session_add_magnet(
    GroveSession* session,
    const char* magnet_uri,
    const char* save_path,
    bool sequential,
    bool start_paused,
    bool metadata_only,
    char* out_hash,
    size_t out_hash_len,
    char* err_buf,
    size_t err_len
);

bool grove_session_add_torrent_file(
    GroveSession* session,
    const char* torrent_path,
    const char* save_path,
    const int32_t* file_priorities,
    size_t file_count,
    bool sequential,
    bool start_paused,
    char* out_hash,
    size_t out_hash_len,
    char* err_buf,
    size_t err_len
);

bool grove_inspect_torrent_file(
    const char* torrent_path,
    char** out_json,
    char* err_buf,
    size_t err_len
);

bool grove_create_torrent(
    const char* source_path,
    const char* output_path,
    const char* trackers_csv,
    const char* comment,
    bool is_private,
    int32_t piece_size_bytes,
    char* err_buf,
    size_t err_len
);

bool grove_session_poll_json(GroveSession* session, char** out_json);
void grove_free_string(char* str);

bool grove_torrent_pause(GroveSession* session, const char* hash_hex);
bool grove_torrent_resume(GroveSession* session, const char* hash_hex);
bool grove_torrent_recheck(GroveSession* session, const char* hash_hex);
// Never deletes downloaded files. delete_partfile only drops libtorrent's hidden .parts file.
bool grove_torrent_remove(GroveSession* session, const char* hash_hex, bool delete_partfile);
bool grove_torrent_restore(GroveSession* session, const char* hash_hex);
void grove_session_purge_removed(GroveSession* session);
bool grove_torrent_stop_sharing(GroveSession* session, const char* hash_hex);
bool grove_torrent_queue_set(GroveSession* session, const char* hash_hex, int32_t position);
bool grove_torrent_set_sequential(GroveSession* session, const char* hash_hex, bool enabled);
bool grove_torrent_set_limits(GroveSession* session, const char* hash_hex, int32_t dl_kbps, int32_t ul_kbps);
bool grove_torrent_set_file_priority(GroveSession* session, const char* hash_hex, int32_t file_index, int32_t priority);
bool grove_torrent_move_storage(GroveSession* session, const char* hash_hex, const char* new_path);
bool grove_torrent_queue_move(GroveSession* session, const char* hash_hex, int32_t delta);

bool grove_torrent_start_with_priorities(
    GroveSession* session,
    const char* hash_hex,
    const int32_t* file_priorities,
    size_t file_count
);
bool grove_session_set_fail_closed(GroveSession* session, bool active, const char* bound_interface, int32_t listen_port);
bool grove_session_is_fail_closed(GroveSession* session);
bool grove_session_pause_all(GroveSession* session);

#ifdef __cplusplus
}
#endif

#endif // GROVE_TORRENT_BRIDGE_H
