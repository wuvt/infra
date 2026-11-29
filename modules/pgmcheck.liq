# WUVT Program Check

settings.log.file.path := "/var/log/liquidsoap/pgmcheck.log"
settings.log.stdout := true
settings.log.level := 4

# The blade sends 48kHz and the archive is written at 48kHz, so nothing in
# this chain resamples.
settings.frame.audio.samplerate := 48000

sdp_file = environment.get("SDP_FILE")
output_path = environment.get("OUTPUT_PATH")

process.run("mkdir -p #{output_path}/current")
process.run("mkdir -p #{output_path}/staging")

# ffmpeg refuses the nested protocols of an sdp unless they are whitelisted,
# and the blade is the only clock in the chain, hence self_sync. The session
# name of the sdp is dropped so it does not land in the flac tags. Silence is
# recorded when the feed goes away, which keeps the hourly files continuous.
air = mksafe(source.drop.metadata(input.ffmpeg(
    id="aoip",
    format="sdp",
    self_sync=true,
    string_args=[("protocol_whitelist", "file,udp,rtp")],
    sdp_file)))

output.file(
    %flac(samplerate=48000, channels=2, compression=7, bits_per_sample=16),
    {time.string("#{output_path}/current/%Y-%m-%d-%H_%M_%S+0000.flac", time=time.make(time.utc()))},
    on_close=fun(s)->process.run("mv -n #{s} #{output_path}/staging/"),
    reopen_when={0m0s},
    air
)
