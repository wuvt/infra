{ interface, streamAddress, streamPort ? 5004, payloadType ? 98, packetTime ? "0.25", sessionName, sink ? "aes67-sink" }:
{ config, pkgs, ... }:
let
	group = "pipewire.ptp";

	# Every node in the group above is timestamped against the card's ptp clock,
	# which phc2sys holds at tai. That is what makes the rtp timestamps the media
	# clock an aes67 receiver expects, rather than an arbitrary base.
	clock = {
		factory = "spa-node-factory";

		args = {
			"factory.name" = "support.node.driver";
			"node.name" = "ptp-driver";
			"node.group" = group;

			# Wins against every other driver, so the group it drives is the
			# one clock the stream is built on.
			"priority.driver" = 100000;

			"clock.name" = "clock.system.ptp";
			"clock.interface" = interface;

			# Lower this if the stream periodically falls out of sync.
			"resync.ms" = 1.5;

			"object.export" = true;
		};
	};

	# What a receiver needs to subscribe, kept in step with the sink below.
	# Built line by line because an sdp cannot carry leading whitespace.
	sdp = pkgs.writeText "am-auto.sdp" (builtins.concatStringsSep "\n" [
		"v=0"
		"o=- 0 0 IN IP4 ${streamAddress}"
		"s=${sessionName}"
		"c=IN IP4 ${streamAddress}/32"
		"t=0 0"
		"m=audio ${toString streamPort} RTP/AVP ${toString payloadType}"
		"a=rtpmap:${toString payloadType} L24/48000/2"
		"a=ptime:${packetTime}"
		"a=mediaclk:direct=0"
		"a=ts-refclk:ptp=traceable"
		"a=recvonly"
		""
	]);
in
{
	services.pipewire = {
		enable = true;

		# No desktop session here: one instance that the stream services
		# connect to.
		systemWide = true;

		# How liquidsoap reaches the sink. Pipewire resamples between the
		# producer's clock and the ptp driven graph, which is what keeps the
		# two from drifting apart.
		pulse.enable = true;

		extraConfig.pipewire."99-aes67" = {
			"context.objects" = [ clock ];

			"context.modules" = [
				{
					name = "libpipewire-module-rtp-sink";

					args = {
						"local.ifname" = interface;
						"destination.ip" = streamAddress;
						"destination.port" = streamPort;
						"net.mtu" = 1280;
						"net.ttl" = 32;

						# Keeps the stream readable on this host, which is how
						# it gets checked against the sdp.
						"net.loop" = true;

						"sess.name" = sessionName;
						"sess.media" = "audio";

						# Quarter millisecond packets: 12 frames of 24 bit
						# stereo, so 84 bytes of udp payload 4000 times a
						# second. One millisecond is the aes67 interoperable
						# value, but the ip-12 mixers hanging off the console
						# blades only take a quarter, and wheatstone's own
						# streams are a quarter throughout.
						"sess.min-ptime" = packetTime;
						"sess.max-ptime" = packetTime;

						# No offset, so the timestamp is the media clock itself
						# and matches the mediaclk:direct=0 in the sdp.
						"sess.ts-offset" = 0;
						"sess.ts-refclk" = "ptp=traceable";

						"sess.latency.msec" = 3;

						"audio.format" = "S24BE";
						"audio.rate" = 48000;
						"audio.channels" = 2;
						"node.channel-names" = [ "CH1" "CH2" ];

						"stream.props" = {
							"node.name" = sink;
							"node.description" = sessionName;
							"media.class" = "Audio/Sink";
							"node.group" = group;

							# A real sink, not a convenience one, and running
							# whether or not anything is feeding it.
							"node.virtual" = false;
							"node.always-process" = true;
							"device.api" = "aes67";

							# The payload type is only a label, but it is the
							# one the receiver has to be told, so it is in the
							# sdp as well.
							"rtp.payload" = payloadType;
						};
					};
				}
			];
		};
	};

	# Pipewire reads its configuration once, at startup, and the drop in above
	# is not part of the unit: without this a changed stream deploys and then
	# does nothing at all until the daemon happens to be restarted by hand.
	systemd.services.pipewire.restartTriggers = [ config.environment.etc.pipewire.source ];
	systemd.services.pipewire-pulse.restartTriggers = [ config.environment.etc.pipewire.source ];

	systemd.services.pipewire = {
		# The sender has to be up whether or not anything is feeding it, so the
		# daemon is started at boot rather than left to the socket. The pulse
		# side stays socket activated: liquidsoap connecting is what needs it.
		wantedBy = [ "multi-user.target" ];

		# The sink sends from the interface's address over the multicast
		# route, so both have to exist by the time this starts.
		wants = [ "network-online.target" ];
		after = [ "network-online.target" ];

		# A packet every millisecond needs the data thread scheduled on time.
		# The unit carries CAP_SYS_NICE but no realtime budget of its own, and
		# without one pipewire falls back to a nice level.
		serviceConfig = {
			LimitRTPRIO = 95;
			LimitMEMLOCK = "4194304";
		};
	};

	environment.etc."am-auto.sdp".source = sdp;
}
