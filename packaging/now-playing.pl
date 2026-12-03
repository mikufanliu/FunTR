#!/usr/bin/perl
# FunTR Now Playing MediaRemote bridge.
# Runs inside Apple platform binary /usr/bin/perl so MediaRemote.framework
# returns full Now Playing metadata on macOS 15.4+.
use strict;
use warnings;
use DynaLoader;

$| = 1;
my ($library, $mode) = @ARGV;
$mode //= "get";
my %entries = (
    get   => "funtr_now_playing_get",
    watch => "funtr_now_playing_watch",
);
die "now-playing: unknown mode\n" unless exists $entries{$mode};
die "usage: now-playing.pl <adapter dylib> [get|watch]\n" unless defined $library && -f $library;

my $handle = DynaLoader::dl_load_file($library, 0)
    or die "now-playing: cannot load adapter: " . DynaLoader::dl_error() . "\n";
my $symbol = DynaLoader::dl_find_symbol($handle, $entries{$mode})
    or die "now-playing: symbol missing: " . DynaLoader::dl_error() . "\n";
DynaLoader::dl_install_xsub("main::funtr_now_playing_run", $symbol);
funtr_now_playing_run();
