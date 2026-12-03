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

output_gain = float_of_string(environment.get("OUTPUT_GAIN"))
aes67_sink = environment.get("AES67_SINK")

# The old path set its operating level in the analog domain, on the way out of
# the sound card. This one has to do it digitally: automation material is
# mastered loud and the crossfades sum, so without a trim the encoder clips.
radio = amplify(lin_of_dB(output_gain), radio)

# And a safety net, so a hot track cannot reach full scale on its own.
radio = limit(threshold=-1., radio)

# Pipewire owns the aes67 side: it packetises against the card's ptp clock, so
# the rtp timestamps are the media clock receivers play against. The writes to
# it block, which is what paces this script: the clock the whole chain runs on
# is the one the packets are stamped with, and there is no second one to drift
# against. The sender sends nothing at all when it runs dry, so a drift here is
# a hole in the stream.
output.pulseaudio(device=aes67_sink, self_sync=true, radio)
