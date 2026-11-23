{ lib, inputs, ... }:
let
	home = "/var/lib/johnny-six";
in
{
	imports = [ inputs.agenix.nixosModules.default ];

	age.secrets.j6-sshkey = {
		file = ../secrets/j6-sshkey.age;
		path = "${home}/.ssh/id_ed25519";
		owner = "johnny-six";
		mode = "0400";
	};

	users = {
		users.johnny-six = {
			isSystemUser = true;
			group = "johnny-six";
			inherit home;
			createHome = true;
		};

		groups.johnny-six = { };
	};
}
