{ basePath, trackmanUrl, streamAddress, streamPort ? 5004, payloadType ? 98, outputGain ? -12, environmentFile ? null }:
{ config, lib, pkgs, inputs, ... }:
let
	python = pkgs.python3.withPackages (ps: [ ps.requests ]);

	johnny-six = pkgs.stdenvNoCC.mkDerivation {
		pname = "johnny-six";
		version = inputs.johnny-six.shortRev;

		src = inputs.johnny-six;

		dontBuild = true;

		installPhase = ''
			install -d $out
			install -m 0444 radio.liq $out/
			install -m 0444 config_env.liq $out/config.liq
			install -m 0444 ${./automation.liq} $out/wuvt.liq
			install -m 0555 get_track.py check_auth.py $out/
		'';
	};

	# What a receiver needs to subscribe, kept in step with the output above.
	# Built line by line because an sdp cannot carry leading whitespace.
	sdp = pkgs.writeText "am-auto.sdp" (lib.concatStringsSep "\n" [
		"v=0"
		"o=- 0 0 IN IP4 ${streamAddress}"
		"s=WUVT AM Automation"
		"c=IN IP4 ${streamAddress}/32"
		"t=0 0"
		"m=audio ${toString streamPort} RTP/AVP ${toString payloadType}"
		"a=rtpmap:${toString payloadType} L24/48000/2"
		"a=ptime:1"
		"a=recvonly"
		""
	]);

	secret = lib.removeSuffix ".age" (builtins.baseNameOf environmentFile);
in
{
	imports = [ inputs.agenix.nixosModules.default ];

	age.secrets = lib.optionalAttrs (environmentFile != null) {
		${secret}.file = environmentFile;
	};

	environment.etc."am-auto.sdp".source = sdp;

	services.liquidsoap.streams.johnny-six = "${johnny-six}/wuvt.liq";

	systemd.services.johnny-six = {
		wants = [ "network-online.target" ];
		after = [ "network-online.target" ];
		path = [ python pkgs.curl ];

		environment = {
			SCRIPT_PATH = "${johnny-six}";
			BASE_PATH = basePath;
			TRACKMAN_URL = trackmanUrl;
			STREAM_ADDRESS = streamAddress;
			STREAM_PORT = toString streamPort;
			PAYLOAD_TYPE = toString payloadType;
			OUTPUT_GAIN = "${toString outputGain}.";
		};

		serviceConfig = lib.optionalAttrs (environmentFile != null) {
			EnvironmentFile = config.age.secrets.${secret}.path;
		};
	};
}
