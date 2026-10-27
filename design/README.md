# perlc

I doubt that I'll ever work on a monolith Perl repository again.  However, I still enjoy working with Perl, and I would like to be able to easily compile check any repository that I create for my own needs.

When I started at a previous gig, they were doing a compile check of their code base that took 30 minutes to run.  Their method was to individually compile check all 4000 packages in the code base which led to exponential growth in computation time due to interdependency and therefore duplication of effort.

My solution was to enable the compile checking to happen in one go by creating a startup script that used the entire code base and compile checking that single file.  This brought the execution time to down to seconds.

I looked at other solutions such as "use_ok", but it never gave me the behavior that I wanted as far as being able to easily trace where a syntax error or warning occurs.

I would like to recreate this script and ability in a way that it could be dropped in place of what I built over there, but also configured for any new repository as well.

