# WUVT Automation

settings.log.file := false
settings.log.stdout := true

settings.server.socket := true
settings.server.socket.path := "/tmp/liquidsoap.sock"

settings.scheduler.fast_queues := 1
settings.scheduler.generic_queues := 6

# Aes67 runs at 48kHz, and the default frame divides evenly into 1ms packets.
settings.frame.audio.samplerate := 48000

%include "radio.liq"

stream_address = environment.get("STREAM_ADDRESS")
stream_port = int_of_string(environment.get("STREAM_PORT"))
payload_type = int_of_string(environment.get("PAYLOAD_TYPE"))
output_gain = float_of_string(environment.get("OUTPUT_GAIN"))

# The old path set its operating level in the analog domain, on the way out of
# the sound card. This one has to do it digitally: automation material is
# mastered loud and the crossfades sum, so without a trim the encoder clips.
radio = amplify(lin_of_dB(output_gain), radio)

# And a safety net, so a hot track cannot reach full scale on its own.
radio = limit(threshold=-1., radio)

# 300 bytes is the rtp header plus 48 frames of 24 bit stereo, which is the 1ms
# packet aes67 receivers expect. The multicast route on the aoip interface is
# what puts this on the right wire.
output.url(
    url="rtp://#{stream_address}:#{stream_port}?pkt_size=300&ttl=1",
    %ffmpeg(
        format="rtp",
        payload_type=payload_type,
        %audio(codec="pcm_s24be", channels=2, samplerate=48000)),
    radio)
