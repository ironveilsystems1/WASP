#!/usr/bin/perl
# pve-backup-jobs.pl — Proxmox's backup jobs (pvesh get /cluster/backup
# --output-format json, on stdin) as one tab-separated line each, for
# lib/proxmox-backup.sh (10.45):
#   id  enabled(0|1)  schedule  storage  all(0|1)  vmids  exclude  pool  comment
# Perl and JSON::PP because every Proxmox VE host has both; jq it does not.
# Exit 1 when the input is not JSON.
use strict;
use warnings;
use JSON::PP;
local $/;
my $in = <STDIN>;
my $jobs = eval { JSON::PP->new->decode($in) };
exit 1 unless ref $jobs eq 'ARRAY';
for my $j (@$jobs) {
    my @f = (
        $j->{id},
        (exists $j->{enabled} ? ($j->{enabled} ? 1 : 0) : 1),
        $j->{schedule} // $j->{starttime} // '',
        $j->{storage},
        ($j->{all} ? 1 : 0),
        $j->{vmid}, $j->{exclude}, $j->{pool}, $j->{comment},
    );
    for (@f) { $_ = defined $_ ? "$_" : ''; s/[\t\n]/ /g; }
    print join("\t", @f), "\n";
}
