{ interface, domain ? 0, priority1 ? 127 }:
{ pkgs, ... }:
let
	# The aes67 media profile: ptp over udp/ipv4, end to end delay, domain 0,
	# and rates inside the ranges the profile allows (sync -4..1, announce 0..4,
	# announce timeout 2..10, delay request -4..5). 8 sync/s is what the aoip
	# devices expect and what wheatnet's clock master blade locks to.
	config = pkgs.writeText "ptp4l.conf" ''
		[global]
		domainNumber		${toString domain}
		priority1		${toString priority1}
		priority2		128
		logSyncInterval		-3
		logAnnounceInterval	0
		announceReceiptTimeout	3
		logMinDelayReqInterval	0
		delay_mechanism		E2E
		network_transport	UDPv4

		# Aes67 is written against ieee 1588-2008, so the messages say 2.0
		# rather than the 2.1 of 1588-2019 that linuxptp sends by default.
		ptp_minor_version	0

		# Generous enough for the software fallback below, and harmless when
		# the card stamps in hardware.
		tx_timestamp_timeout	50

		# Tai minus utc, unchanged since 2017.
		utc_offset		37

		summary_interval	6
	'';

	# A card that stamps in hardware is worth two orders of magnitude of
	# accuracy, but a vm has none, so the mode follows the card.
	hardwareStamping = pkgs.writeShellScript "ptp-hardware-stamping" ''
		${pkgs.ethtool}/bin/ethtool -T ${interface} | grep -q hardware-transmit
	'';

	run = pkgs.writeShellScript "ptp4l" ''
		if ${hardwareStamping}; then
			stamping=hardware
		else
			stamping=software
		fi

		echo "using $stamping timestamping on ${interface}"

		exec ${pkgs.linuxptp}/bin/ptp4l -f ${config} -i ${interface} --time_stamping "$stamping"
	'';
in
{
	systemd.services.ptp4l = {
		description = "PTP grandmaster for the aoip network";

		wantedBy = [ "multi-user.target" ];
		wants = [ "network-online.target" ];
		after = [ "network-online.target" ];

		serviceConfig = {
			ExecStart = "${run}";
			Restart = "always";
			RestartSec = 5;
			ProtectHome = true;
			PrivateTmp = true;
		};
	};

	# With hardware stamping the announced time comes off the card, which is
	# free running until something disciplines it.
	systemd.services.phc2sys = {
		description = "Discipline the aoip card's clock from the system clock";

		wantedBy = [ "multi-user.target" ];
		after = [ "ptp4l.service" ];
		partOf = [ "ptp4l.service" ];

		serviceConfig = {
			# Nothing to discipline when the card stamps in software, and a
			# failing condition skips the unit rather than failing it.
			ExecCondition = "${hardwareStamping}";

			# -w takes the utc offset from ptp4l, so the card holds tai while
			# the system clock holds utc. Without it the time announced to the
			# aoip network is wrong by the leap seconds.
			ExecStart = "${pkgs.linuxptp}/bin/phc2sys -c ${interface} -s CLOCK_REALTIME -w";
			Restart = "always";
			RestartSec = 5;
			ProtectHome = true;
			PrivateTmp = true;
		};
	};

	environment.systemPackages = [ pkgs.linuxptp ];

	# Event and general messages. The group is the only multicast address the
	# end to end delay mechanism uses.
	networking = {
		firewall.interfaces.${interface}.allowedUDPPorts = [ 319 320 ];

		interfaces.${interface}.ipv4.routes = [{
			address = "224.0.1.129";
			prefixLength = 32;
		}];
	};
}
