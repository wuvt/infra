{ sdpFile, aoipInterface, streamHost, streamPort, metaName, metaDescription, metaGenre, metaUrl, mountPrefix, trackmanUrl, trackmanPeriod ? 10, metricsPort, passwordFile }:
{ config, lib, pkgs, inputs, ... }:
let
	sdpLines = map (lib.removeSuffix "\r") (lib.splitString "\n" (builtins.readFile sdpFile));
	mediaLine = lib.findFirst (lib.hasPrefix "m=audio ") (throw "${builtins.baseNameOf sdpFile}: no m=audio line") sdpLines;
	rtpPort = lib.toInt (lib.elemAt (lib.splitString " " mediaLine) 1);

	# The stream script reads the password from the environment, so it is only
	# ever read from the credential by a shell builtin.
	run = pkgs.writeShellScript "stream-generator" ''
		set -euo pipefail

		export STREAM_PASSWORD="$(<"$CREDENTIALS_DIRECTORY/stream-password")"

		exec ${pkgs.liquidsoap}/bin/liquidsoap ${./stream-generator.liq}
	'';

	secret = lib.removeSuffix ".age" (builtins.baseNameOf passwordFile);
in
{
	imports = [ inputs.agenix.nixosModules.default ];

	age.secrets.${secret}.file = passwordFile;

	services.liquidsoap.streams.stream-generator = ./stream-generator.liq;

	networking.firewall = {
		interfaces.${aoipInterface}.allowedUDPPorts = [ rtpPort ];

		# Without the queries the switch ages the group out of its snooping
		# table and stops forwarding the stream.
		extraCommands = ''
			iptables -w -A nixos-fw -i ${aoipInterface} -p igmp -j nixos-fw-accept
		'';
	};

	systemd.services.stream-generator = {
		wants = [ "network-online.target" ];

		# Not a requirement, since the outputs retry on their own, but starting
		# first just means one failed connect per mount in the journal.
		after = [ "icecast.service" ];

		environment = {
			SDP_FILE = "${sdpFile}";
			STREAM_HOST = streamHost;
			STREAM_PORT = toString streamPort;
			META_NAME = metaName;
			META_DESCRIPTION = metaDescription;
			META_GENRE = metaGenre;
			META_URL = metaUrl;
			MOUNT_PREFIX = mountPrefix;
			TRACKMAN_URL = trackmanUrl;
			TRACKMAN_PERIOD = "${toString trackmanPeriod}.";
			METRICS_PORT = toString metricsPort;
		};

		serviceConfig = {
			ExecStart = lib.mkForce "${run}";
			LoadCredential = [ "stream-password:${config.age.secrets.${secret}.path}" ];
		};
	};
}
