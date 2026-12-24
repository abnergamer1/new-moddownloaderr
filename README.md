**!! AI SLOP ALERT !! - All changes to the original script were added with the usage of Claude**

`moddownloaderr` - a bash script that downloads tracker created module music files (.mod, .med, .xm, .it, .s3m) from modarchive.org. You can use various category or search criteria, as well as save locations for each download session, or set the maximum number of tracks to download. This is a quick way to get a huge mod library on your computer.

### History
Based on the modarchive script by Fernando Sancho AKA 'toptnc' - https://github.com/toptnc/modarchive, modifications by Justin Wierbonski aka Demonic Sweaters - https://github.com/demonicsweaters/moddownloader, and updates by Milkii Brewster - https://github.com/mxmilkiib/moddownloaderr

0.2 - the initial fork and basic clean-up

0.3 - mostly about fixing genre downloads

0.4 - a major bugfix and further polishing

0.5 - added flag/condition mixing and flags
      -f and -r, plus a Powershell port


### Install 
Required packages:
* wget
* sed
* grep
* awk

Quick setup:
```
mkdir ~/bin
cd ~/bin
git clone https://github.com/abnergamer1/new-moddownloaderr
ln -s moddownloaderr/moddownloaderr
```

### Usage
Warning: do not run multiple copies at the same time.

```
usage: ./moddownloaderr [option]

Mod Downloaderr options:
  -h               Show this help message
  -n <number>      Optionally cap the total number of tracks to download
  -s <section>     Download from selected section: Can be one of this
       uploads     This is a list of the recent member upload activity, 80 files
       new         Same a uploads but using search engine, 150 files
       featured    These modules have been nominated by the crew for either
                     outstanding quality, technique or creativity (or
                     combination of).
       favourites  These modules have been nominated by the members via their
                     favourites.
       downloads   The top 1000 most downloaded modules, recorded since circa
                     2002.
       topscore    This chart lists the most revered modules on the archive.
       random      Ramdom module from entire archive
   -a <artist>     Search in artist database
   -m <module>     Search in module database (Title and Filename)
   -g <genrenum>   Download a specific genre. Enter the modarchive.org
                     genre number (use -h to list them via echo_genres).
   -r <n> [<m>]    Only keep modules whose rating falls in this range (0-10).
                     One number: exact rating only, e.g. -r 7 keeps only
                       modules rated exactly 7.
                     Two numbers: inclusive range, e.g. -r 2 5 keeps
                       ratings 2 through 5. -r 7 10 behaves like the old
                       "7 or higher". -r 0 5 behaves like "5 or lower".
                     Works with -g and -s alike. Unrated modules are
                     always excluded when -r is used.
   -f <ext> [<ext> ...]
                   Only download modules with these file extensions.
                     Every word after -f (up to the next flag) is one
                     format, e.g. -f it mptm xm mod. Case-insensitive;
                     a leading "." or "*." is ignored. Works with every
                     mode and combines with -r. Quote it if you write
                     "*.it" so the shell doesn't expand the glob.
   -d              Enable debug message output.

Hint: Use + symbol instead blankspaces in search strings.

Hint 2: If you're running Mac OSX, you must first run this command before the
script will run:
  function _wget() { curl "" -o  ; }; alias wget='_wget'

Hint 3: Use 'MDDEBUG=1 moddownloaderr' to enable debug output.

Hint 4: Some tracks are in more than one genre category. Use dupeguru to remove
duplicate files.
```
