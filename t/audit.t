use strict;
use warnings;
use Test::More;
use File::Temp qw(tempfile);
use JSON::PP qw(encode_json decode_json);
sub run {
 my ($d,$start)=@_;
 my ($temp,$path)=tempfile(UNLINK=>1);
 print $temp encode_json($d);
 close $temp;
 open my $proc,'-|',$^X,'audit.pl',$path,$start//'a' or die $!;
 my $s=do{local $/; <$proc>};
 close $proc;
 return ($?>>8,(defined($s) && length($s))?decode_json($s):undef);
}
my $plan={lots=>[{id=>'a',kind=>'source'},{id=>'b',kind=>'produced'},
 {id=>'c',kind=>'produced'},{id=>'d',kind=>'produced'}],
 transformations=>[
 {id=>'form',inputs=>['a'],outputs=>['c','b']},
 {id=>'join',inputs=>['b','c'],outputs=>['d']}],
 dispatches=>[{id=>'delivery',lot=>'d'}]};
my ($exit,$j)=run($plan);
is $exit,0,'complete snapshot passes';
is_deeply [map {$_->{lot}} @{$j->{reached}}],[qw(a b c d)],'deterministic breadth-first';
is_deeply $j->{reached}[3]{via},{from=>'b',event=>'join'},'stable evidence at merge';
is_deeply $j->{dispatches},[{id=>'delivery',lot=>'d'}],'reach dispatch once';
($exit,$j)=run($plan,'c');
is_deeply [map {$_->{lot}} @{$j->{reached}}],[qw(c d)],'direction only follows downstream';
push @{$plan->{lots}}, {id=>'orphan',kind=>'produced'};
push @{$plan->{transformations}}, {id=>'rework',inputs=>['d'],outputs=>['b','unknown']};
push @{$plan->{dispatches}}, {id=>'extra',lot=>'unknown'};
($exit,$j)=run($plan);
is $exit,1,'incomplete evidence exits 1';
is_deeply [sort map {$_->{code}} @{$j->{findings}}],[qw(cycle-edge dispatch-unknown-lot missing-production multiple-producers unknown-lot)],'detect cycle, absent records, conflicting producer';
ok !$j->{reached}[4]{registered},'referenced non-inventory lot retained and marked';
is scalar(@{$j->{dispatches}}),2,'dispatch linked through partial breadcrumb';
push @{$plan->{lots}}, {id=>'a',kind=>'source'};
($exit,$j)=run($plan);
is $exit,2,'invalid duplicate rejected';
ok !defined($j),'invalid data gives no misleading report';
done_testing;
