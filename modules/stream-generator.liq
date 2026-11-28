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

# ffmpeg refuses the nested protocols of an sdp unless they are whitelisted, and
# the optimod is the only clock in the chain, hence self_sync. The session name
# of the sdp is dropped so it does not become the listeners' track title.
live = mksafe(source.drop.metadata(input.ffmpeg(
    id="aoip",
    format="sdp",
    self_sync=true,
    string_args=[("protocol_whitelist", "file,udp,rtp")],
    sdp_file)))

# Nothing on the air chain knows what is on the air: the djs log their tracks in
# trackman and automation posts to it, so the latest track is polled back from
# there. Only changes are inserted, since every insertion is a metadata update
# for the listeners.
latest_track = ref(("", ""))

def poll_latest_track() =
    try
        response = http.get(trackman_url, timeout=10.)

        if response.status_code == 200 then
            let json.parse (tracklog : {artist?: string, title?: string}) = response

            artist = tracklog.artist ?? ""
            title = tracklog.title ?? ""

            if (artist, title) != latest_track() and (artist != "" or title != "") then
                latest_track := (artist, title)
                log(label="latest_track", "Artist=#{artist} Title=#{title}")
                live.insert_metadata(new_track=false, [("artist", artist), ("title", title)])
            end
        else
            log(label="latest_track", "trackman returned #{response.status_code}")
        end
    catch err do
        log(label="latest_track", "#{err}")
    end

    trackman_period
end

if trackman_url != "" then
    thread.run.recurrent(fast=false, delay=0., poll_latest_track)
end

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
