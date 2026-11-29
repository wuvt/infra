{ sdpFile, aoipInterface, remoteArchiveUrl, remoteArchivePath, remoteArchiveUser }:
{ lib, pkgs, inputs, ... }:
let
	sdpLines = map (lib.removeSuffix "\r") (lib.splitString "\n" (builtins.readFile sdpFile));
	mediaLine = lib.findFirst (lib.hasPrefix "m=audio ") (throw "${builtins.baseNameOf sdpFile}: no m=audio line") sdpLines;
	rtpPort = lib.toInt (lib.elemAt (lib.splitString " " mediaLine) 1);

	pgmcheck = pkgs.stdenvNoCC.mkDerivation {
		pname = "pgmcheck";
		version = inputs.pgmcheck.shortRev;

		src = inputs.pgmcheck;

		dontBuild = true;

		installPhase = ''
			install -d $out
			install -m 0555 pgmcheck_move.sh $out/
		'';
	};

	outputPath = "/var/lib/pgmcheck";
in
{
	imports = [ ../users/johnny-six.nix ];

	users.users.johnny-six.extraGroups = [ "liquidsoap" ];

	services.liquidsoap.streams.pgmcheck = ./pgmcheck.liq;

	networking.firewall.interfaces.${aoipInterface}.allowedUDPPorts = [ rtpPort ];

	systemd.services.pgmcheck = {
		wants = [ "network-online.target" ];
		after = [ "network-online.target" ];

		environment = {
			SDP_FILE = "${sdpFile}";
			OUTPUT_PATH = outputPath;
		};

		serviceConfig = {
			StateDirectory = "pgmcheck";
			StateDirectoryMode = "0775";
			UMask = "0002";
		};
	};

	services.cron.systemCronJobs = [
		"1 * * * * johnny-six OUTPUT_PATH=${outputPath} REMOTE_ARCHIVE_URL=${remoteArchiveUrl} REMOTE_ARCHIVE_PATH=${remoteArchivePath} REMOTE_ARCHIVE_USER=${remoteArchiveUser} ${pgmcheck}/pgmcheck_move.sh"
	];
}
