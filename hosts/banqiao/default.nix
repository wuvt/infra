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

		./network.nix
	];

}
