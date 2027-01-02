#include "TorrentBridge.h"

#include <libtorrent/add_torrent_params.hpp>
#include <libtorrent/alert_types.hpp>
#include <libtorrent/announce_entry.hpp>
#include <libtorrent/bencode.hpp>
#include <libtorrent/create_torrent.hpp>
#include <libtorrent/download_priority.hpp>
#include <libtorrent/error_code.hpp>
#include <libtorrent/load_torrent.hpp>
#include <libtorrent/magnet_uri.hpp>
#include <libtorrent/peer_info.hpp>
#include <libtorrent/read_resume_data.hpp>
#include <libtorrent/session.hpp>
#include <libtorrent/session_params.hpp>
#include <libtorrent/settings_pack.hpp>
#include <libtorrent/torrent_handle.hpp>
#include <libtorrent/torrent_info.hpp>
#include <libtorrent/torrent_status.hpp>
#include <libtorrent/write_resume_data.hpp>

#include <algorithm>
#include <chrono>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <filesystem>
#include <fstream>
#include <functional>
#include <iomanip>
#include <memory>
#include <mutex>
#include <sstream>
#include <string>
#include <unordered_map>
#include <vector>

namespace fs = std::filesystem;

struct PendingEvent {
    std::string kind;  // stable identifier, localized by the app
    std::string id;    // info hash, when the event belongs to a torrent
    std::string detail;
    bool important;
};

struct GroveSession {
    std::mutex mu;
    std::unique_ptr<lt::session> session;
    std::string state_dir;
    std::unordered_map<std::string, lt::torrent_handle> handles;
    std::vector<PendingEvent> events;
    bool fail_closed = false;
    bool enable_pex = true;
};

static void set_error(char* buf, size_t len, const std::string& msg) {
    if (!buf || len == 0) return;
    std::snprintf(buf, len, "%s", msg.c_str());
}

static char* dup_string(const std::string& s) {
    char* out = static_cast<char*>(std::malloc(s.size() + 1));
    if (!out) return nullptr;
    std::memcpy(out, s.c_str(), s.size() + 1);
    return out;
}

static std::string json_escape(const std::string& input) {
    std::ostringstream o;
    for (unsigned char c : input) {
        switch (c) {
            case '"':  o << "\\\""; break;
            case '\\': o << "\\\\"; break;
            case '\b': o << "\\b";  break;
            case '\f': o << "\\f";  break;
            case '\n': o << "\\n";  break;
            case '\r': o << "\\r";  break;
            case '\t': o << "\\t";  break;
            default:
                if (c < 0x20) {
                    o << "\\u" << std::hex << std::setw(4) << std::setfill('0') << static_cast<int>(c) << std::dec;
                } else {
                    o << static_cast<char>(c);
                }
        }
    }
    return o.str();
}

static std::string hash_to_hex(const lt::info_hash_t& ih) {
    std::ostringstream oss;
    oss << std::hex << std::setfill('0');
    if (ih.has_v1()) {
        for (auto b : ih.v1) {
            oss << std::setw(2) << static_cast<int>(static_cast<unsigned char>(b));
        }
    } else if (ih.has_v2()) {
        for (auto b : ih.v2) {
            oss << std::setw(2) << static_cast<int>(static_cast<unsigned char>(b));
        }
    }
    return oss.str();
}

static std::vector<char> read_file_bytes(const fs::path& p) {
    std::ifstream ifs(p, std::ios::binary);
    if (!ifs) return {};
    return std::vector<char>((std::istreambuf_iterator<char>(ifs)), std::istreambuf_iterator<char>());
}

static void write_file_bytes(const fs::path& p, const std::vector<char>& data) {
    std::ofstream ofs(p, std::ios::binary | std::ios::trunc);
    if (!ofs) return;
    ofs.write(data.data(), static_cast<std::streamsize>(data.size()));
}

static bool is_checking(const lt::torrent_status& st) {
    return st.state == lt::torrent_status::checking_files
        || st.state == lt::torrent_status::checking_resume_data;
}

// Everything the user asked for is on disk. True as well when some files were skipped.
static bool is_done(const lt::torrent_status& st) {
    return st.has_metadata && st.total_wanted > 0 && st.is_finished && !is_checking(st);
}

static std::string map_state(const lt::torrent_status& st) {
    if (st.errc) return "error";
    if (st.has_metadata && st.total_wanted == 0 && !is_checking(st)) return "paused";
    if (static_cast<bool>(st.flags & lt::torrent_flags::paused)) {
        // Paused by libtorrent's queue, not by the user: it will start on its own.
        if (static_cast<bool>(st.flags & lt::torrent_flags::auto_managed)) return "queued";
        return is_done(st) ? "completed" : "paused";
    }
    switch (st.state) {
        case lt::torrent_status::checking_files:
        case lt::torrent_status::checking_resume_data:
            return "checking";
        case lt::torrent_status::downloading_metadata:
            return "fetchingMetadata";
        case lt::torrent_status::downloading:
            return "downloading";
        case lt::torrent_status::finished:
        case lt::torrent_status::seeding:
            return "seeding";
        default:
            return "paused";
    }
}

static fs::path resume_dir(const std::string& state_dir) { return fs::path(state_dir) / "resume"; }

static void save_resume_buffer(const std::string& state_dir, const std::string& hex, const lt::add_torrent_params& params) {
    if (state_dir.empty() || hex.empty()) return;
    try {
        fs::create_directories(resume_dir(state_dir));
        write_file_bytes(resume_dir(state_dir) / (hex + ".fastresume"), lt::write_resume_data_buf(params));
    } catch (...) {}
}

static void apply_pex(const GroveSession* s, lt::torrent_handle& h) {
    if (s->enable_pex) h.unset_flags(lt::torrent_flags::disable_pex);
    else h.set_flags(lt::torrent_flags::disable_pex);
}

// Returns how many save_resume_data requests were answered (saved or failed).
static int process_alerts(GroveSession* s) {
    int answered = 0;
    std::vector<lt::alert*> alerts;
    s->session->pop_alerts(&alerts);
    for (lt::alert* a : alerts) {
        if (auto* ra = lt::alert_cast<lt::save_resume_data_alert>(a)) {
            ++answered;
            // A removed torrent must not come back on the next launch.
            std::string hex = ra->handle.is_valid() ? hash_to_hex(ra->handle.info_hashes()) : "";
            if (s->handles.count(hex)) save_resume_buffer(s->state_dir, hex, ra->params);
        } else if (lt::alert_cast<lt::save_resume_data_failed_alert>(a)) {
            ++answered;
        } else if (auto* ma = lt::alert_cast<lt::metadata_received_alert>(a)) {
            s->events.push_back({"metadata", hash_to_hex(ma->handle.info_hashes()), "", false});
            ma->handle.save_resume_data(lt::torrent_handle::save_info_dict);
        } else if (auto* fa = lt::alert_cast<lt::torrent_finished_alert>(a)) {
            fa->handle.save_resume_data(lt::torrent_handle::save_info_dict);
        } else if (auto* pa = lt::alert_cast<lt::torrent_paused_alert>(a)) {
            pa->handle.save_resume_data(lt::torrent_handle::save_info_dict);
        } else if (auto* mv = lt::alert_cast<lt::storage_moved_alert>(a)) {
            s->events.push_back({"moved", hash_to_hex(mv->handle.info_hashes()), mv->storage_path(), false});
            mv->handle.save_resume_data(lt::torrent_handle::save_info_dict);
        } else if (auto* mf = lt::alert_cast<lt::storage_moved_failed_alert>(a)) {
            s->events.push_back({"moveFailed", hash_to_hex(mf->handle.info_hashes()), mf->error.message(), true});
        } else if (auto* ea = lt::alert_cast<lt::torrent_error_alert>(a)) {
            s->events.push_back({"error", hash_to_hex(ea->handle.info_hashes()), ea->error.message(), true});
        }
    }
    return answered;
}

static void index_handles(GroveSession* s) {
    s->handles.clear();
    for (const auto& h : s->session->get_torrents()) {
        if (h.is_valid()) {
            s->handles[hash_to_hex(h.info_hashes())] = h;
        }
    }
}

extern "C" {

GroveSession* grove_session_create(
    const char* state_dir,
    int32_t listen_port,
    char* err_buf,
    size_t err_len
) {
    try {
        auto cs = std::make_unique<GroveSession>();
        if (state_dir && state_dir[0] != '\0') {
            cs->state_dir = state_dir;
            fs::create_directories(fs::path(cs->state_dir) / "resume");
        }

        lt::settings_pack pack;
        (void)listen_port;
        pack.set_str(lt::settings_pack::user_agent, "Grove/0.2 libtorrent/" LIBTORRENT_VERSION);
        pack.set_int(
            lt::settings_pack::alert_mask,
            lt::alert_category::error
                | lt::alert_category::status
                | lt::alert_category::storage
                | lt::alert_category::tracker
        );

        lt::session_params sp(pack);
        if (!cs->state_dir.empty()) {
            fs::path state_path = fs::path(cs->state_dir) / "session.state";
            auto bytes = read_file_bytes(state_path);
            if (!bytes.empty()) {
                lt::error_code ec;
                lt::bdecode_node node = lt::bdecode(bytes, ec);
                if (!ec) {
                    sp = lt::read_session_params(node, lt::save_state_flags_t::all());
                    sp.settings.set_int(
                        lt::settings_pack::alert_mask,
                        lt::alert_category::error
                            | lt::alert_category::status
                            | lt::alert_category::storage
                            | lt::alert_category::tracker
                    );
                }
            }
        }

        // Start silent. grove_session_apply_settings opens the network once the
        // user's interface, proxy and limits are known, so nothing leaks before that.
        sp.settings.set_str(lt::settings_pack::listen_interfaces, "127.0.0.1:0");
        sp.settings.set_str(lt::settings_pack::outgoing_interfaces, "127.0.0.1");
        sp.settings.set_bool(lt::settings_pack::enable_dht, false);
        sp.settings.set_bool(lt::settings_pack::enable_lsd, false);
        sp.settings.set_bool(lt::settings_pack::enable_upnp, false);
        sp.settings.set_bool(lt::settings_pack::enable_natpmp, false);

        cs->session = std::make_unique<lt::session>(std::move(sp));
        cs->session->pause();

        // Restore saved .fastresume torrents
        if (!cs->state_dir.empty()) {
            fs::path rdir = fs::path(cs->state_dir) / "resume";
            if (fs::exists(rdir)) {
                for (const auto& entry : fs::directory_iterator(rdir)) {
                    if (entry.path().extension() == ".fastresume") {
                        auto data = read_file_bytes(entry.path());
                        if (data.empty()) continue;
                        lt::error_code ec;
                        lt::add_torrent_params atp = lt::read_resume_data(data, ec);
                        if (!ec) {
                            cs->session->add_torrent(std::move(atp), ec);
                        }
                    }
                }
            }
        }

        index_handles(cs.get());
        return cs.release();
    } catch (const std::exception& e) {
        set_error(err_buf, err_len, e.what());
        return nullptr;
    } catch (...) {
        set_error(err_buf, err_len, "Unknown error creating libtorrent session");
        return nullptr;
    }
}

void grove_session_request_resume_data(GroveSession* session) {
    if (!session) return;
    std::lock_guard<std::mutex> lock(session->mu);
    try {
        for (auto& h : session->session->get_torrents()) {
            if (h.is_valid()) {
                h.save_resume_data(lt::torrent_handle::save_info_dict | lt::torrent_handle::only_if_modified);
            }
        }
    } catch (...) {}
}

void grove_session_save_state(GroveSession* session, const char* state_dir) {
    if (!session) return;
    std::lock_guard<std::mutex> lock(session->mu);
    try {
        std::string dir = (state_dir && state_dir[0] != '\0') ? state_dir : session->state_dir;
        if (dir.empty()) return;
        fs::create_directories(dir);
        auto sp = session->session->session_state();
        std::vector<char> buf = lt::write_session_params_buf(sp);
        write_file_bytes(fs::path(dir) / "session.state", buf);
    } catch (...) {}
}

void grove_session_destroy(GroveSession* session) {
    if (!session) return;
    try {
        {
            // Ask for resume data and wait for it, otherwise the last progress is lost on quit.
            std::lock_guard<std::mutex> lock(session->mu);
            session->session->pause();
            index_handles(session);
            process_alerts(session);
            int pending = 0;
            for (auto& kv : session->handles) {
                if (!kv.second.is_valid()) continue;
                kv.second.save_resume_data(lt::torrent_handle::save_info_dict);
                ++pending;
            }
            auto deadline = std::chrono::steady_clock::now() + std::chrono::seconds(5);
            while (pending > 0 && std::chrono::steady_clock::now() < deadline) {
                session->session->wait_for_alert(lt::milliseconds(200));
                pending -= process_alerts(session);
            }
        }
        grove_session_save_state(session, nullptr);
        std::lock_guard<std::mutex> lock(session->mu);
        session->handles.clear();
        session->session.reset();
    } catch (...) {}
    delete session;
}

bool grove_session_apply_settings(
    GroveSession* session,
    const GroveEngineSettings* s,
    char* err_buf,
    size_t err_len
) {
    if (!session || !s) return false;
    std::lock_guard<std::mutex> lock(session->mu);
    try {
        session->enable_pex = s->enable_pex;
        for (auto& h : session->session->get_torrents()) {
            if (h.is_valid()) apply_pex(session, h);
        }

        lt::settings_pack pack;
        // Fail-closed interface binding
        int port = s->listen_port > 0 ? s->listen_port : 51413;
        bool has_bound = s->bound_interface && s->bound_interface[0] != '\0' && std::string(s->bound_interface) != "Any";
        if (s->fail_closed) {
            // Hard fail-closed: bind to loopback only, disable discovery/UPnP, and pause the entire session
            pack.set_str(lt::settings_pack::listen_interfaces, "127.0.0.1:0");
            pack.set_str(lt::settings_pack::outgoing_interfaces, "127.0.0.1");
            pack.set_bool(lt::settings_pack::enable_dht, false);
            pack.set_bool(lt::settings_pack::enable_lsd, false);
            pack.set_bool(lt::settings_pack::enable_upnp, false);
            pack.set_bool(lt::settings_pack::enable_natpmp, false);
            pack.set_int(lt::settings_pack::download_rate_limit, 0);
            pack.set_int(lt::settings_pack::upload_rate_limit, 0);
            session->fail_closed = true;
            session->session->apply_settings(pack);
            session->session->pause();
            return true;
        }

        session->fail_closed = false;
        if (has_bound) {
            std::string iface = s->bound_interface;
            pack.set_str(lt::settings_pack::listen_interfaces, iface + ":" + std::to_string(port));
            pack.set_str(lt::settings_pack::outgoing_interfaces, iface);
        } else {
            std::string listen_if = "0.0.0.0:" + std::to_string(port) + ",[::]:" + std::to_string(port);
            pack.set_str(lt::settings_pack::listen_interfaces, listen_if);
            pack.set_str(lt::settings_pack::outgoing_interfaces, "");
        }

        pack.set_bool(lt::settings_pack::enable_dht, s->enable_dht);
        pack.set_bool(lt::settings_pack::enable_lsd, s->enable_lpd);
        pack.set_bool(lt::settings_pack::enable_upnp, s->enable_upnp);
        pack.set_bool(lt::settings_pack::enable_natpmp, s->enable_upnp);

        int dl_limit = s->download_limit_kbps > 0 ? s->download_limit_kbps * 1024 : 0;
        int ul_limit = s->upload_limit_kbps > 0 ? s->upload_limit_kbps * 1024 : 0;
        pack.set_int(lt::settings_pack::download_rate_limit, dl_limit);
        pack.set_int(lt::settings_pack::upload_rate_limit, ul_limit);

        if (s->max_active_downloads > 0) pack.set_int(lt::settings_pack::active_downloads, s->max_active_downloads);
        if (s->max_active_seeds > 0) pack.set_int(lt::settings_pack::active_seeds, s->max_active_seeds);
        if (s->max_active_torrents > 0) pack.set_int(lt::settings_pack::active_limit, s->max_active_torrents);

        // Encryption
        switch (s->encryption_mode) {
            case 1: // forced
                pack.set_int(lt::settings_pack::out_enc_policy, lt::settings_pack::pe_forced);
                pack.set_int(lt::settings_pack::in_enc_policy, lt::settings_pack::pe_forced);
                break;
            case 2: // disabled
                pack.set_int(lt::settings_pack::out_enc_policy, lt::settings_pack::pe_disabled);
                pack.set_int(lt::settings_pack::in_enc_policy, lt::settings_pack::pe_disabled);
                break;
            default: // enabled
                pack.set_int(lt::settings_pack::out_enc_policy, lt::settings_pack::pe_enabled);
                pack.set_int(lt::settings_pack::in_enc_policy, lt::settings_pack::pe_enabled);
                break;
        }

        // Proxy
        switch (s->proxy_type) {
            case 1: pack.set_int(lt::settings_pack::proxy_type, lt::settings_pack::socks5); break;
            case 2: pack.set_int(lt::settings_pack::proxy_type, lt::settings_pack::socks5_pw); break;
            case 3: pack.set_int(lt::settings_pack::proxy_type, lt::settings_pack::http); break;
            case 4: pack.set_int(lt::settings_pack::proxy_type, lt::settings_pack::http_pw); break;
            default: pack.set_int(lt::settings_pack::proxy_type, lt::settings_pack::none); break;
        }
        if (s->proxy_type != 0 && s->proxy_host) {
            pack.set_str(lt::settings_pack::proxy_hostname, s->proxy_host);
            pack.set_int(lt::settings_pack::proxy_port, s->proxy_port > 0 ? s->proxy_port : 1080);
            if (s->proxy_username) pack.set_str(lt::settings_pack::proxy_username, s->proxy_username);
            if (s->proxy_password) pack.set_str(lt::settings_pack::proxy_password, s->proxy_password);
            pack.set_bool(lt::settings_pack::proxy_peer_connections, true);
            pack.set_bool(lt::settings_pack::proxy_tracker_connections, true);
            pack.set_bool(lt::settings_pack::proxy_hostnames, true);
        }

        session->session->apply_settings(pack);
        if (session->session->is_paused()) {
            session->session->resume();
        }
        return true;
    } catch (const std::exception& e) {
        set_error(err_buf, err_len, e.what());
        return false;
    }
}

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
) {
    if (!session || !magnet_uri || !save_path) return false;
    std::lock_guard<std::mutex> lock(session->mu);
    try {
        lt::error_code ec;
        lt::add_torrent_params atp = lt::parse_magnet_uri(magnet_uri, ec);
        if (ec) {
            set_error(err_buf, err_len, ec.message());
            return false;
        }
        atp.save_path = save_path;
        if (sequential) atp.flags |= lt::torrent_flags::sequential_download;
        if (metadata_only) {
            // Fetch metadata ONLY — write zero content bytes until user chooses files
            atp.flags |= lt::torrent_flags::default_dont_download;
        }
        if (!session->enable_pex) atp.flags |= lt::torrent_flags::disable_pex;
        if (start_paused) {
            atp.flags |= lt::torrent_flags::paused;
            atp.flags &= ~lt::torrent_flags::auto_managed;
        }
        lt::torrent_handle h = session->session->add_torrent(std::move(atp), ec);
        if (ec) {
            set_error(err_buf, err_len, ec.message());
            return false;
        }
        std::string hex = hash_to_hex(h.info_hashes());
        session->handles[hex] = h;
        if (out_hash && out_hash_len > 0) std::snprintf(out_hash, out_hash_len, "%s", hex.c_str());
        h.save_resume_data(lt::torrent_handle::save_info_dict);
        return true;
    } catch (const std::exception& e) {
        set_error(err_buf, err_len, e.what());
        return false;
    }
}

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
) {
    if (!session || !torrent_path || !save_path) return false;
    std::lock_guard<std::mutex> lock(session->mu);
    try {
        lt::add_torrent_params atp = lt::load_torrent_file(torrent_path);
        atp.save_path = save_path;
        if (file_priorities && file_count > 0) {
            atp.file_priorities.clear();
            atp.file_priorities.reserve(file_count);
            for (size_t i = 0; i < file_count; ++i) {
                atp.file_priorities.push_back(lt::download_priority_t(static_cast<uint8_t>(std::clamp(file_priorities[i], 0, 7))));
            }
        }
        if (sequential) atp.flags |= lt::torrent_flags::sequential_download;
        if (!session->enable_pex) atp.flags |= lt::torrent_flags::disable_pex;
        if (start_paused) {
            atp.flags |= lt::torrent_flags::paused;
            atp.flags &= ~lt::torrent_flags::auto_managed;
        }
        lt::error_code ec;
        lt::torrent_handle h = session->session->add_torrent(std::move(atp), ec);
        if (ec) {
            set_error(err_buf, err_len, ec.message());
            return false;
        }
        std::string hex = hash_to_hex(h.info_hashes());
        session->handles[hex] = h;
        if (out_hash && out_hash_len > 0) std::snprintf(out_hash, out_hash_len, "%s", hex.c_str());
        h.save_resume_data(lt::torrent_handle::save_info_dict);
        return true;
    } catch (const std::exception& e) {
        set_error(err_buf, err_len, e.what());
        return false;
    }
}

bool grove_inspect_torrent_file(
    const char* torrent_path,
    char** out_json,
    char* err_buf,
    size_t err_len
) {
    if (!torrent_path || !out_json) return false;
    try {
        lt::torrent_info ti(torrent_path);
        std::ostringstream oss;
        oss << "{";
        oss << "\"name\":\"" << json_escape(ti.name()) << "\",";
        oss << "\"totalSize\":" << ti.total_size() << ",";
        oss << "\"pieceCount\":" << ti.num_pieces() << ",";
        oss << "\"files\":[";
        const auto& fs_storage = ti.files();
        for (int i = 0; i < fs_storage.num_files(); ++i) {
            if (i > 0) oss << ",";
            lt::file_index_t fi(i);
            oss << "{\"id\":" << i
                << ",\"path\":\"" << json_escape(fs_storage.file_path(fi)) << "\""
                << ",\"size\":" << fs_storage.file_size(fi) << "}";
        }
        oss << "]}";
        *out_json = dup_string(oss.str());
        return true;
    } catch (const std::exception& e) {
        set_error(err_buf, err_len, e.what());
        return false;
    }
}

bool grove_create_torrent(
    const char* source_path,
    const char* output_path,
    const char* trackers_csv,
    const char* comment,
    bool is_private,
    int32_t piece_size_bytes,
    char* err_buf,
    size_t err_len
) {
    if (!source_path || !output_path) return false;
    try {
        fs::path src(source_path);
        lt::file_storage fs_storage;
        lt::add_files(fs_storage, src.string());
        if (fs_storage.num_files() == 0) {
            set_error(err_buf, err_len, "No files found at source path");
            return false;
        }
        lt::create_torrent t(fs_storage, piece_size_bytes > 0 ? piece_size_bytes : 0);
        if (trackers_csv && trackers_csv[0] != '\0') {
            std::istringstream iss(trackers_csv);
            std::string url;
            int tier = 0;
            while (std::getline(iss, url, '\n')) {
                // trim whitespace
                while (!url.empty() && (url.back() == '\r' || url.back() == ' ')) url.pop_back();
                while (!url.empty() && url.front() == ' ') url.erase(url.begin());
                if (!url.empty()) {
                    t.add_tracker(url, tier++);
                }
            }
        }
        if (comment && comment[0] != '\0') t.set_comment(comment);
        t.set_creator("Grove");
        t.set_priv(is_private);

        std::string parent = src.has_parent_path() ? src.parent_path().string() : ".";
        lt::set_piece_hashes(t, parent);

        lt::entry entry = t.generate();
        std::vector<char> buf;
        lt::bencode(std::back_inserter(buf), entry);
        write_file_bytes(output_path, buf);
        return true;
    } catch (const std::exception& e) {
        set_error(err_buf, err_len, e.what());
        return false;
    }
}

bool grove_session_poll_json(GroveSession* session, char** out_json) {
    if (!session || !out_json) return false;
    std::lock_guard<std::mutex> lock(session->mu);
    try {
        index_handles(session);
        process_alerts(session);

        std::ostringstream oss;
        oss << "{\"torrents\":[";
        bool first = true;
        for (auto& kv : session->handles) {
            const std::string& hex = kv.first;
            lt::torrent_handle& h = kv.second;
            if (!h.is_valid()) continue;

            lt::torrent_status st = h.status(lt::torrent_handle::query_pieces | lt::torrent_handle::query_name | lt::torrent_handle::query_save_path);
            if (!first) oss << ",";
            first = false;

            int64_t total_size = st.total_wanted > 0 ? st.total_wanted : st.total;
            double reported_progress = (st.has_metadata && st.total_wanted == 0) ? 0.0 : st.progress;
            double ratio = st.all_time_download > 0
                ? static_cast<double>(st.all_time_upload) / static_cast<double>(st.all_time_download)
                : 0.0;
            int64_t eta = -1;
            if (st.download_payload_rate > 0 && st.total_wanted > st.total_wanted_done) {
                eta = (st.total_wanted - st.total_wanted_done) / st.download_payload_rate;
            }
            bool seq = static_cast<bool>(st.flags & lt::torrent_flags::sequential_download);

            oss << "{";
            oss << "\"id\":\"" << json_escape(hex) << "\",";
            oss << "\"name\":\"" << json_escape(st.name.empty() ? hex : st.name) << "\",";
            oss << "\"state\":\"" << map_state(st) << "\",";
            oss << "\"progress\":" << reported_progress << ",";
            oss << "\"totalSize\":" << total_size << ",";
            oss << "\"downloadedBytes\":" << st.total_wanted_done << ",";
            oss << "\"uploadedBytes\":" << st.all_time_upload << ",";
            oss << "\"downloadRate\":" << st.download_payload_rate << ",";
            oss << "\"uploadRate\":" << st.upload_payload_rate << ",";
            oss << "\"seedsConnected\":" << st.num_seeds << ",";
            oss << "\"seedsTotal\":" << st.list_seeds << ",";
            oss << "\"peersConnected\":" << st.num_peers << ",";
            oss << "\"peersTotal\":" << st.list_peers << ",";
            oss << "\"etaSeconds\":" << eta << ",";
            oss << "\"ratio\":" << ratio << ",";
            oss << "\"isFinished\":" << (is_done(st) ? "true" : "false") << ",";
            oss << "\"everDownloaded\":" << st.all_time_download << ",";
            oss << "\"seedingSeconds\":" << lt::total_seconds(st.finished_duration) << ",";
            oss << "\"addedTime\":" << static_cast<int64_t>(st.added_time) << ",";
            oss << "\"queuePosition\":" << static_cast<int>(st.queue_position) << ",";
            oss << "\"savePath\":\"" << json_escape(st.save_path) << "\",";
            oss << "\"sequential\":" << (seq ? "true" : "false") << ",";
            oss << "\"downloadLimitKBps\":" << (h.download_limit() > 0 ? h.download_limit() / 1024 : 0) << ",";
            oss << "\"uploadLimitKBps\":" << (h.upload_limit() > 0 ? h.upload_limit() / 1024 : 0) << ",";
            oss << "\"errorMessage\":\"" << (st.errc ? json_escape(st.errc.message()) : "") << "\",";

            // Downsampled piece map (at most 160 buckets for crisp UI rendering)
            int total_pieces = static_cast<int>(st.pieces.size());
            int buckets = std::min(total_pieces, 160);
            oss << "\"pieceCount\":" << total_pieces << ",\"pieces\":[";
            if (buckets > 0) {
                for (int b = 0; b < buckets; ++b) {
                    if (b > 0) oss << ",";
                    int start = (b * total_pieces) / buckets;
                    int end = ((b + 1) * total_pieces) / buckets;
                    bool all_done = true;
                    bool any_done = false;
                    for (int p = start; p < std::max(start + 1, end); ++p) {
                        if (st.pieces.get_bit(lt::piece_index_t(p))) any_done = true;
                        else all_done = false;
                    }
                    oss << (all_done ? 2 : (any_done ? 1 : 0));
                }
            }
            oss << "],";

            // Files
            oss << "\"files\":[";
            if (auto ti = h.torrent_file()) {
                std::vector<int64_t> file_prog;
                h.file_progress(file_prog);
                auto prios = h.get_file_priorities();
                const auto& fs_storage = ti->files();
                for (int i = 0; i < fs_storage.num_files(); ++i) {
                    if (i > 0) oss << ",";
                    lt::file_index_t fi(i);
                    int64_t done = (i < static_cast<int>(file_prog.size())) ? file_prog[i] : 0;
                    int prio = (i < static_cast<int>(prios.size())) ? static_cast<int>(static_cast<uint8_t>(prios[i])) : 4;
                    oss << "{\"id\":" << i
                        << ",\"path\":\"" << json_escape(fs_storage.file_path(fi)) << "\""
                        << ",\"size\":" << fs_storage.file_size(fi)
                        << ",\"downloaded\":" << done
                        << ",\"priority\":" << prio << "}";
                }
            }
            oss << "],";

            // Trackers
            oss << "\"trackers\":[";
            auto trackers = h.trackers();
            for (size_t i = 0; i < trackers.size(); ++i) {
                if (i > 0) oss << ",";
                const auto& tr = trackers[i];
                std::string tstatus = tr.endpoints.empty() ? "Idle" : "Working";
                int seeds = 0, leechers = 0;
                std::string msg;
                if (!tr.endpoints.empty()) {
                    const auto& ep = tr.endpoints.front();
                    if (!ep.info_hashes.empty()) {
                        const auto& ih_info = ep.info_hashes.front();
                        seeds = ih_info.scrape_complete;
                        leechers = ih_info.scrape_incomplete;
                        msg = ih_info.message;
                        if (ih_info.last_error) tstatus = "Error";
                    }
                }
                oss << "{\"id\":\"" << json_escape(tr.url) << "\""
                    << ",\"url\":\"" << json_escape(tr.url) << "\""
                    << ",\"tier\":" << static_cast<int>(tr.tier)
                    << ",\"status\":\"" << json_escape(tstatus) << "\""
                    << ",\"seeds\":" << std::max(0, seeds)
                    << ",\"leechers\":" << std::max(0, leechers)
                    << ",\"message\":\"" << json_escape(msg) << "\"}";
            }
            oss << "],";

            // Peers (cap at 40 for snappy UI)
            oss << "\"peers\":[";
            std::vector<lt::peer_info> peers;
            h.get_peer_info(peers);
            size_t pcount = std::min<size_t>(peers.size(), 40);
            for (size_t i = 0; i < pcount; ++i) {
                if (i > 0) oss << ",";
                const auto& pi = peers[i];
                std::string addr = pi.ip.address().to_string() + ":" + std::to_string(pi.ip.port());
                oss << "{\"id\":\"" << json_escape(addr) << "\""
                    << ",\"address\":\"" << json_escape(addr) << "\""
                    << ",\"client\":\"" << json_escape(pi.client) << "\""
                    << ",\"downloadRate\":" << pi.down_speed
                    << ",\"uploadRate\":" << pi.up_speed
                    << ",\"progress\":" << pi.progress << "}";
            }
            oss << "]}";
        }

        oss << "],\"events\":[";
        for (size_t i = 0; i < session->events.size(); ++i) {
            if (i > 0) oss << ",";
            const auto& ev = session->events[i];
            oss << "{\"kind\":\"" << json_escape(ev.kind) << "\""
                << ",\"id\":\"" << json_escape(ev.id) << "\""
                << ",\"detail\":\"" << json_escape(ev.detail) << "\""
                << ",\"important\":" << (ev.important ? "true" : "false") << "}";
        }
        session->events.clear();
        oss << "]}";

        *out_json = dup_string(oss.str());
        return true;
    } catch (...) {
        return false;
    }
}

void grove_free_string(char* str) {
    if (str) std::free(str);
}

static bool with_handle(GroveSession* session, const char* hash_hex, const std::function<void(lt::torrent_handle&)>& fn) {
    if (!session || !hash_hex) return false;
    std::lock_guard<std::mutex> lock(session->mu);
    auto it = session->handles.find(hash_hex);
    if (it == session->handles.end() || !it->second.is_valid()) {
        index_handles(session);
        it = session->handles.find(hash_hex);
        if (it == session->handles.end() || !it->second.is_valid()) return false;
    }
    try {
        fn(it->second);
        return true;
    } catch (...) {
        return false;
    }
}

bool grove_torrent_pause(GroveSession* session, const char* hash_hex) {
    return with_handle(session, hash_hex, [](lt::torrent_handle& h) {
        h.unset_flags(lt::torrent_flags::auto_managed);
        h.pause();
    });
}

bool grove_torrent_resume(GroveSession* session, const char* hash_hex) {
    return with_handle(session, hash_hex, [](lt::torrent_handle& h) {
        h.set_flags(lt::torrent_flags::auto_managed);
        h.resume();
    });
}

bool grove_torrent_recheck(GroveSession* session, const char* hash_hex) {
    return with_handle(session, hash_hex, [](lt::torrent_handle& h) {
        h.force_recheck();
    });
}

bool grove_torrent_remove(GroveSession* session, const char* hash_hex, bool delete_partfile) {
    if (!session || !hash_hex) return false;
    std::lock_guard<std::mutex> lock(session->mu);
    auto it = session->handles.find(hash_hex);
    if (it == session->handles.end() || !it->second.is_valid()) return false;
    try {
        // Keep the resume data aside so the removal can be undone.
        if (!session->state_dir.empty()) {
            fs::path dir = resume_dir(session->state_dir);
            fs::path file = dir / (std::string(hash_hex) + ".fastresume");
            std::error_code ec;
            fs::create_directories(dir / "removed", ec);
            fs::rename(file, dir / "removed" / file.filename(), ec);
        }
        // Downloaded files are never deleted here. The app moves them to the Trash.
        session->session->remove_torrent(
            it->second,
            delete_partfile ? lt::session::delete_partfile : lt::remove_flags_t{}
        );
        session->handles.erase(it);
        return true;
    } catch (...) {
        return false;
    }
}

bool grove_torrent_restore(GroveSession* session, const char* hash_hex) {
    if (!session || !hash_hex || session->state_dir.empty()) return false;
    std::lock_guard<std::mutex> lock(session->mu);
    try {
        fs::path dir = resume_dir(session->state_dir);
        fs::path file = dir / "removed" / (std::string(hash_hex) + ".fastresume");
        auto data = read_file_bytes(file);
        if (data.empty()) return false;
        lt::error_code ec;
        lt::add_torrent_params atp = lt::read_resume_data(data, ec);
        if (ec) return false;
        lt::torrent_handle h = session->session->add_torrent(std::move(atp), ec);
        if (ec) return false;
        session->handles[hash_to_hex(h.info_hashes())] = h;
        std::error_code fec;
        fs::rename(file, dir / file.filename(), fec);
        return true;
    } catch (...) {
        return false;
    }
}

void grove_session_purge_removed(GroveSession* session) {
    if (!session || session->state_dir.empty()) return;
    std::lock_guard<std::mutex> lock(session->mu);
    std::error_code ec;
    fs::remove_all(resume_dir(session->state_dir) / "removed", ec);
}

// Stops sharing a finished torrent. auto_managed has to go, or the queue resumes it.
bool grove_torrent_stop_sharing(GroveSession* session, const char* hash_hex) {
    return with_handle(session, hash_hex, [](lt::torrent_handle& h) {
        h.unset_flags(lt::torrent_flags::auto_managed);
        h.pause(lt::torrent_handle::graceful_pause);
        h.save_resume_data(lt::torrent_handle::save_info_dict);
    });
}

bool grove_torrent_queue_set(GroveSession* session, const char* hash_hex, int32_t position) {
    return with_handle(session, hash_hex, [position](lt::torrent_handle& h) {
        h.queue_position_set(lt::queue_position_t(std::max(0, position)));
    });
}

bool grove_torrent_set_sequential(GroveSession* session, const char* hash_hex, bool enabled) {
    return with_handle(session, hash_hex, [enabled](lt::torrent_handle& h) {
        if (enabled) h.set_flags(lt::torrent_flags::sequential_download);
        else h.unset_flags(lt::torrent_flags::sequential_download);
    });
}

bool grove_torrent_set_limits(GroveSession* session, const char* hash_hex, int32_t dl_kbps, int32_t ul_kbps) {
    return with_handle(session, hash_hex, [dl_kbps, ul_kbps](lt::torrent_handle& h) {
        h.set_download_limit(dl_kbps > 0 ? dl_kbps * 1024 : -1);
        h.set_upload_limit(ul_kbps > 0 ? ul_kbps * 1024 : -1);
    });
}

bool grove_torrent_set_file_priority(GroveSession* session, const char* hash_hex, int32_t file_index, int32_t priority) {
    return with_handle(session, hash_hex, [file_index, priority](lt::torrent_handle& h) {
        h.file_priority(
            lt::file_index_t(file_index),
            lt::download_priority_t(static_cast<uint8_t>(std::clamp(priority, 0, 7)))
        );
    });
}

bool grove_torrent_move_storage(GroveSession* session, const char* hash_hex, const char* new_path) {
    if (!new_path) return false;
    return with_handle(session, hash_hex, [new_path](lt::torrent_handle& h) {
        h.move_storage(new_path, lt::move_flags_t::fail_if_exist);
    });
}

bool grove_torrent_queue_move(GroveSession* session, const char* hash_hex, int32_t delta) {
    return with_handle(session, hash_hex, [delta](lt::torrent_handle& h) {
        if (delta < 0) h.queue_position_up();
        else if (delta > 0) h.queue_position_down();
    });
}

bool grove_torrent_start_with_priorities(
    GroveSession* session,
    const char* hash_hex,
    const int32_t* file_priorities,
    size_t file_count
) {
    return with_handle(session, hash_hex, [file_priorities, file_count](lt::torrent_handle& h) {
        if (file_priorities && file_count > 0) {
            std::vector<lt::download_priority_t> prios;
            prios.reserve(file_count);
            for (size_t i = 0; i < file_count; ++i) {
                prios.push_back(lt::download_priority_t(static_cast<uint8_t>(std::clamp(file_priorities[i], 0, 7))));
            }
            h.prioritize_files(prios);
        }
        h.set_flags(lt::torrent_flags::auto_managed);
        h.resume();
        h.save_resume_data(lt::torrent_handle::save_info_dict);
    });
}

bool grove_session_set_fail_closed(GroveSession* session, bool active, const char* bound_interface, int32_t listen_port) {
    if (!session) return false;
    std::lock_guard<std::mutex> lock(session->mu);
    try {
        lt::settings_pack pack;
        int port = listen_port > 0 ? listen_port : 51413;
        if (active) {
            pack.set_str(lt::settings_pack::listen_interfaces, "127.0.0.1:0");
            pack.set_str(lt::settings_pack::outgoing_interfaces, "127.0.0.1");
            pack.set_bool(lt::settings_pack::enable_dht, false);
            pack.set_bool(lt::settings_pack::enable_lsd, false);
            pack.set_bool(lt::settings_pack::enable_upnp, false);
            pack.set_bool(lt::settings_pack::enable_natpmp, false);
            session->fail_closed = true;
            session->session->apply_settings(pack);
            session->session->pause();
        } else {
            bool has_bound = bound_interface && bound_interface[0] != '\0' && std::string(bound_interface) != "Any";
            if (has_bound) {
                std::string iface = bound_interface;
                pack.set_str(lt::settings_pack::listen_interfaces, iface + ":" + std::to_string(port));
                pack.set_str(lt::settings_pack::outgoing_interfaces, iface);
            } else {
                pack.set_str(lt::settings_pack::listen_interfaces, "0.0.0.0:" + std::to_string(port) + ",[::]:" + std::to_string(port));
                pack.set_str(lt::settings_pack::outgoing_interfaces, "");
            }
            session->fail_closed = false;
            session->session->apply_settings(pack);
            session->session->resume();
        }
        return true;
    } catch (...) {
        return false;
    }
}

bool grove_session_is_fail_closed(GroveSession* session) {
    if (!session) return false;
    std::lock_guard<std::mutex> lock(session->mu);
    return session->fail_closed;
}

bool grove_session_pause_all(GroveSession* session) {
    if (!session) return false;
    std::lock_guard<std::mutex> lock(session->mu);
    try {
        for (auto& h : session->session->get_torrents()) {
            if (h.is_valid()) {
                h.unset_flags(lt::torrent_flags::auto_managed);
                h.pause();
            }
        }
        return true;
    } catch (...) {
        return false;
    }
}

} // extern "C"
