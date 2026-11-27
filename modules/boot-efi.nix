{
	fileSystems."/boot" = {
		device = "/dev/disk/by-label/BOOT";
		fsType = "vfat";
		options = [ "umask=0077" ];
	};

	boot.loader = {
		grub = {
			enable = true;
			efiSupport = true;
			device = "nodev";
		};
		efi.canTouchEfiVariables = true;
	};
}
