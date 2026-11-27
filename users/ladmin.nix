{ config, inputs, ... }:
{
	imports = [ inputs.agenix.nixosModules.default ];

	age.secrets.ladmin-password-hash.file = ../secrets/ladmin-password-hash.age;

	users = {
		mutableUsers = false;

		users.ladmin = {
			isNormalUser = true;
			description = "Local Administrator";
			uid = 1000;
			extraGroups = [ "wheel" ];
			hashedPasswordFile = config.age.secrets.ladmin-password-hash.path;
			openssh.authorizedKeys.keyFiles = [ ../keys/ladmin.authorized_keys ];
		};
	};
}
