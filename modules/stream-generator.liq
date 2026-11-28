# WUVT FM Stream

settings.log.file.path := "/var/log/liquidsoap/stream-generator.log"
settings.log.stdout := true
settings.log.level := 4

sdp_file = environment.get("SDP_FILE")
stream_host = environment.get("STREAM_HOST")
stream_port = int_of_string(environment.get("STREAM_PORT"))
stream_password = environment.get("STREAM_PASSWORD")
meta_name = environment.get("META_NAME")
meta_description = environment.get("META_DESCRIPTION")
meta_genre = environment.get("META_GENRE")
meta_url = environment.get("META_URL")
mount_prefix = environment.get("MOUNT_PREFIX")
trackman_url = environment.get("TRACKMAN_URL")
trackman_period = float_of_string(environment.get("TRACKMAN_PERIOD"))
metrics_port = int_of_string(environment.get("METRICS_PORT"))

# Only prometheus reads the metrics, and it runs on this host.
settings.harbor.bind_addrs := ["127.0.0.1"]

# ffmpeg refuses the nested protocols of an sdp unless they are whitelisted, and
# the optimod is the only clock in the chain, hence self_sync. The session name
# of the sdp is dropped so it does not become the listeners' track title.
aoip = input.ffmpeg(
    id="aoip",
    format="sdp",
    self_sync=true,
    string_args=[("protocol_whitelist", "file,udp,rtp")],
    sdp_file)

live = mksafe(source.drop.metadata(aoip))

# Levels for the dashboard. Both operators stay in the chain feeding the
# encoders, so they see every frame rather than only the scrape instants, and
# each one carries its own method, so both handles are kept.
peaked = peak(id="peak", duration=0.1, live)
live = rms(id="rms", duration=0.5, peaked)

# A scrape every few seconds would walk straight past a short overshoot, so the
# last ten seconds of peaks are kept and the loudest is reported alongside the
# instantaneous pair. A window rather than a reset on read keeps a scrape from
# stealing the overshoot from whoever reads next.
peak_window = ref([])

def sample_peak() =
    peak_window := list.prefix(100, list.add(peaked.peak(), peak_window()))
    0.1
end

thread.run.recurrent(delay=0., sample_peak)

def peak_held() =
    list.fold(max, 0., peak_window())
end

# Silence is -inf dB, which is useless on a graph, so levels are floored.
def dbfs(level) =
    dB_of_lin(max(level, 0.000001))
end

# Nothing on the air chain knows what is on the air: the djs log their tracks in
# trackman and automation posts to it, so the latest track is polled back from
# there. Only changes are inserted, since every insertion is a metadata update
# for the listeners.
latest_track = ref(("", ""))
latest_track_changes = ref(0)
latest_track_at = ref(0.)
trackman_errors = ref(0)

def poll_latest_track() =
    try
        response = http.get(trackman_url, timeout=10.)

        if response.status_code == 200 then
            let json.parse (tracklog : {artist?: string, title?: string}) = response

            artist = tracklog.artist ?? ""
            title = tracklog.title ?? ""

            if (artist, title) != latest_track() and (artist != "" or title != "") then
                latest_track := (artist, title)
                latest_track_changes := latest_track_changes() + 1
                latest_track_at := time()
                log(label="latest_track", "Artist=#{artist} Title=#{title}")
                live.insert_metadata(new_track=false, [("artist", artist), ("title", title)])
            end
        else
            trackman_errors := trackman_errors() + 1
            log(label="latest_track", "trackman returned #{response.status_code}")
        end
    catch err do
        trackman_errors := trackman_errors() + 1
        log(label="latest_track", "#{err}")
    end

    trackman_period
end

if trackman_url != "" then
    thread.run.recurrent(fast=false, delay=0., poll_latest_track)
end

def metrics(_) =
    http.response(
        content_type="text/plain; version=0.0.4",
        data="# HELP stream_audio_rms_dbfs Rms level of the aoip feed over a 0.5s window.
# TYPE stream_audio_rms_dbfs gauge
stream_audio_rms_dbfs #{dbfs(live.rms())}
# HELP stream_audio_peak_dbfs Peak level of the aoip feed over a 0.1s window.
# TYPE stream_audio_peak_dbfs gauge
stream_audio_peak_dbfs #{dbfs(peaked.peak())}
# HELP stream_audio_peak_hold_dbfs Loudest peak over the last ten seconds.
# TYPE stream_audio_peak_hold_dbfs gauge
stream_audio_peak_hold_dbfs #{dbfs(peak_held())}
# HELP stream_aoip_connected Whether the rtp feed from the optimod is decoding.
# TYPE stream_aoip_connected gauge
stream_aoip_connected #{if aoip.is_ready() then 1 else 0 end}
# HELP stream_latest_track_changes_total Metadata updates pushed to the mounts.
# TYPE stream_latest_track_changes_total counter
stream_latest_track_changes_total #{latest_track_changes()}
# HELP stream_latest_track_timestamp_seconds Unix time of the last metadata update.
# TYPE stream_latest_track_timestamp_seconds gauge
stream_latest_track_timestamp_seconds #{latest_track_at()}
# HELP stream_trackman_errors_total Failed trackman polls.
# TYPE stream_trackman_errors_total counter
stream_trackman_errors_total #{trackman_errors()}
")
end

harbor.http.register.simple(port=metrics_port, method="GET", "/metrics", metrics)

output.icecast(
    %vorbis.cbr(samplerate=44100, channels=2, bitrate=128),
    host=stream_host, port=stream_port, password=stream_password,
    name=meta_name ^ " [Vorbis 128 kbps]",
    description=meta_description, genre=meta_genre,
    url=meta_url, mount=mount_prefix ^ ".ogg", live)
output.icecast(
    %vorbis.cbr(samplerate=44100, channels=2, bitrate=64),
    host=stream_host, port=stream_port, password=stream_password,
    name=meta_name ^ " [Vorbis 64 kbps]",
    description=meta_description, genre=meta_genre,
    url=meta_url, mount=mount_prefix ^ "-lb.ogg", live)
output.icecast(
    %vorbis.cbr(samplerate=44100, channels=2, bitrate=320),
    host=stream_host, port=stream_port, password=stream_password,
    name=meta_name ^ " [Vorbis 320 kbps]",
    description=meta_description, genre=meta_genre,
    url=meta_url, mount=mount_prefix ^ "-hq.ogg", live)

output.icecast(
    %fdkaac(channels=2, samplerate=44100, bitrate=128, aot="mpeg4_aac_lc", transmux="adts"),
    host=stream_host, port=stream_port, password=stream_password,
    name=meta_name ^ " [AAC 128 kbps]",
    description=meta_description, genre=meta_genre,
    url=meta_url, mount=mount_prefix ^ ".aac", live)
output.icecast(
    %fdkaac(channels=2, samplerate=44100, bitrate=64, aot="mpeg4_aac_lc", transmux="adts"),
    host=stream_host, port=stream_port, password=stream_password,
    name=meta_name ^ " [AAC 64 kbps]",
    description=meta_description, genre=meta_genre,
    url=meta_url, mount=mount_prefix ^ "-lb.aac", live)
output.icecast(
    %fdkaac(channels=2, samplerate=44100, bitrate=320, aot="mpeg4_aac_lc", transmux="adts"),
    host=stream_host, port=stream_port, password=stream_password,
    name=meta_name ^ " [AAC 320 kbps]",
    description=meta_description, genre=meta_genre,
    url=meta_url, mount=mount_prefix ^ "-hq.aac", live)
