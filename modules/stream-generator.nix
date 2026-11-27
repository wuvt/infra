{ alsaInput, streamHost, streamPort, metaName, metaDescription, metaGenre, metaUrl, mountPrefix, passwordFile }:
{ config, lib, pkgs, inputs, ... }:
let
	stream-generator = pkgs.stdenvNoCC.mkDerivation {
		pname = "stream-generator";
		version = inputs.stream-generator.shortRev;

		src = inputs.stream-generator;

		dontBuild = true;

		installPhase = ''
			install -d $out
			install -m 0444 stream.liq $out/
			sed "s|/var/log/stream-generator.log|/var/log/liquidsoap/stream-generator.log|" config_docker.liq > $out/config.liq
			chmod 0444 $out/config.liq
		'';
	};

	# The stream script reads the password from the environment, so it is only
	# ever read from the credential by a shell builtin.
	run = pkgs.writeShellScript "stream-generator" ''
		set -euo pipefail

		export STREAM_PASSWORD="$(<"$CREDENTIALS_DIRECTORY/stream-password")"

		exec ${pkgs.liquidsoap}/bin/liquidsoap ${stream-generator}/stream.liq
	'';

	secret = lib.removeSuffix ".age" (builtins.baseNameOf passwordFile);
in
{
	imports = [ inputs.agenix.nixosModules.default ];

	age.secrets.${secret}.file = passwordFile;

	services.liquidsoap.streams.stream-generator = "${stream-generator}/stream.liq";

	systemd.services.stream-generator = {
		wants = [ "network-online.target" ];

		environment = {
			ALSA_INPUT = alsaInput;
			STREAM_HOST = streamHost;
			STREAM_PORT = toString streamPort;
			META_NAME = metaName;
			META_DESCRIPTION = metaDescription;
			META_GENRE = metaGenre;
			META_URL = metaUrl;
			MOUNT_PREFIX = mountPrefix;
		};

		serviceConfig = {
			ExecStart = lib.mkForce "${run}";
			LoadCredential = [ "stream-password:${config.age.secrets.${secret}.path}" ];
		};
	};
}
