{ alsaInput, remoteArchiveUrl, remoteArchivePath, remoteArchiveUser }:
{ pkgs, inputs, ... }:
let
	pgmcheck = pkgs.stdenvNoCC.mkDerivation {
		pname = "pgmcheck";
		version = inputs.pgmcheck.shortRev;

		src = inputs.pgmcheck;

		dontBuild = true;

		installPhase = ''
			install -d $out
			install -m 0444 pgmcheck.liq $out/
			install -m 0444 config_docker.liq $out/config.liq
			install -m 0555 pgmcheck_move.sh $out/
		'';
	};

	outputPath = "/var/lib/pgmcheck";
in
{
	imports = [ ../users/johnny-six.nix ];

	users.users.johnny-six.extraGroups = [ "liquidsoap" ];

	services.liquidsoap.streams.pgmcheck = "${pgmcheck}/pgmcheck.liq";

	systemd.services.pgmcheck = {
		environment = {
			ALSA_INPUT = alsaInput;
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
