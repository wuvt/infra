{ ... }:
{
	imports = [
		../../modules/base.nix
		../../modules/disks.nix
		../../modules/comin.nix
		../../modules/openssh.nix
		../../users/ladmin.nix
		../../modules/hostkey.nix
		(import ../../modules/automation.nix {
			alsaOutput = "plughw:CARD=ICUSBAUDIO7D,DEV=0";
			basePath = "http://titanic.wuvt.vt.edu/automation";
			trackmanUrl = "https://trackman-am.apps.wuvt.vt.edu/api/automation/log";
			environmentFile = ../../secrets/am-johnny-six.env.age;
		})
		(import ../../modules/pgmcheck.nix {
			alsaInput = "plughw:CARD=ICUSBAUDIO7D,DEV=0";
			remoteArchiveUrl = "titanic.wuvt.vt.edu";
			remoteArchivePath = "/fire/archive/pgmcheck/am";
			remoteArchiveUser = "johnny-six";
		})

		./network.nix
	];

	programs.ssh.knownHosts."titanic.wuvt.vt.edu".publicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAILFmwIKgUVEAgUEQ+C0NUaRH0coggYnEQSeJ/8ZNYuGl";
}
