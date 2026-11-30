{ ... }:
{
	imports = [
		../../modules/base.nix
		../../modules/disks.nix
		../../modules/comin.nix
		../../modules/openssh.nix
		../../users/ladmin.nix
		../../modules/hostkey.nix

		./network.nix
	];

}
