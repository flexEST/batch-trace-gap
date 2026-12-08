#!/usr/bin/env perl
use strict;
use warnings;
use JSON::PP qw(decode_json);
sub check { die "$_[1]\n" unless $_[0] }
sub id { defined $_[0] && !ref $_[0] && $_[0] =~ /\A[A-Za-z0-9][A-Za-z0-9_.-]{0,59}\z/ }
my ($file,$start)=@ARGV;
eval {
check(@ARGV==2 && id($start),'usage: perl audit.pl PLAN.json START_LOT');
open my $fh,'<:raw',$file or die "cannot open input: $!\n";
my $n=read $fh,my $raw,1_000_001;
check(defined $n && $n<=1_000_000,'unreadable or over 1 MB');
my $d=decode_json($raw);
check(ref $d eq 'HASH','expected an object');
for(qw(lots transformations dispatches)) { check(ref $d->{$_} eq 'ARRAY',"expected array $_") }
my (%lot,%event,%parents,%out,%seen_dispatch);
my @findings;
my $edges=0;
my $flag=sub { push @findings,{code=>shift,@_} };
for my $l (@{$d->{lots}}) {
 check(ref $l eq 'HASH' && id($l->{id}) && ($l->{kind}//'') =~ /\A(?:source|produced)\z/,'invalid lot');
 check(!exists $lot{$l->{id}},'duplicate lot id');
 $lot{$l->{id}}=$l->{kind};
}
check(exists $lot{$start},'unknown start lot');
for my $tr (@{$d->{transformations}}) {
 check(ref $tr eq 'HASH' && id($tr->{id}),'invalid transformation');
 my $e=$tr->{id};
 check(!$event{$e}++,'duplicate transformation id');
 for my $key(qw(inputs outputs)) {
  check(ref $tr->{$key} eq 'ARRAY' && @{$tr->{$key}},"empty or invalid $key in $e");
  my %ids;
  for my $x (@{$tr->{$key}}) {
   check(id($x) && !$ids{$x}++,"invalid or duplicate lot in $e/$key");
   $flag->('unknown-lot',event=>$e,lot=>$x,field=>$key) unless exists $lot{$x};
  }
 }
 $edges+=@{$tr->{inputs}} * @{$tr->{outputs}};
 check($edges<=100_000,"more than 100000 expanded lineage edges");
 for my $y (@{$tr->{outputs}}) { push @{$parents{$y}},$e }
 for my $x (@{$tr->{inputs}}) { push @{$out{$x}},map {[$_, $e]} @{$tr->{outputs}} }
}
for my $x(sort keys %lot) {
 my @p=sort @{$parents{$x}//[]};
 $flag->('missing-production',lot=>$x) if $lot{$x} eq 'produced' && !@p;
 $flag->('multiple-producers',lot=>$x,events=>\@p) if @p>1;
 $flag->('source-has-producer',lot=>$x,events=>\@p) if @p && $lot{$x} eq 'source';
}
for my $x(keys %out) {
 @{$out{$x}}=sort {$a->[0] cmp $b->[0] || $a->[1] cmp $b->[1]} @{$out{$x}};
}
# Iterative depth-first walk of all registered/referenced nodes. Gray edges
# witness cycles, including disconnected components and self-loops.
my %color;
for my $root (sort keys %{{%lot,%out,%parents}}) {
 next if $color{$root};
 my @stack=([$root,0]); $color{$root}=1;
 while(@stack) {
  my ($u,$i)=@{$stack[-1]};
  my $links=$out{$u}//[];
  if($i>=@$links) { $color{$u}=2; pop @stack; next }
  ++$stack[-1][1];
  my ($v,$e)=@{$links->[$i]};
  if(($color{$v}//0)==1) { $flag->('cycle-edge',from=>$u,to=>$v,event=>$e) }
  if(!$color{$v}) { $color{$v}=1; push @stack,[$v,0] }
 }
}
my %prev=($start=>undef);
my @queue=($start);
for(my $i=0;$i<@queue;$i++) {
 my $u=$queue[$i];
 for my $link(@{$out{$u}//[]}) {
  my ($v,$e)=@$link;
  next if exists $prev{$v};
  $prev{$v}={from=>$u,event=>$e}; push @queue,$v;
 }
}
my @reached=map {{lot=>$_,registered=>exists $lot{$_}?JSON::PP::true:JSON::PP::false,via=>$prev{$_}}} @queue;
my @ship;
for my $s (@{$d->{dispatches}}) {
 check(ref $s eq 'HASH' && id($s->{id}) && id($s->{lot}),'invalid dispatch');
 check(!$seen_dispatch{$s->{id}}++,'duplicate dispatch id');
 $flag->('dispatch-unknown-lot',dispatch=>$s->{id},lot=>$s->{lot}) unless exists $lot{$s->{lot}};
 push @ship,{id=>$s->{id},lot=>$s->{lot}} if exists $prev{$s->{lot}};
}
my $j=JSON::PP->new->canonical->utf8;
@findings=sort { $j->encode($a) cmp $j->encode($b) } @findings;
@ship=sort { $a->{id} cmp $b->{id} } @ship;
print $j->pretty->encode({start=>$start,reached=>\@reached,dispatches=>\@ship,findings=>\@findings});
exit(@findings?1:0);
};
print STDERR "batch-trace-gap: $@";
exit 2;
