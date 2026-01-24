# NUWBB Analytics

## Overview

The purpose of this repository is to store all of the documents and code used for the primary web development project for the NU Women's Basketball team for the 2025-26 season.

A partial prototype of the site is currently hosted on Netlify at can be found at [this link](https://nuwbb-livestats.netlify.app/).

The core functionality of the site is the provide team and player scouting reports, game reports, self-scouting information, studies, and live in-game statistics.

As more information is added to this repository and previous information is organized and curated, more will be provided here about the contents and their purposes.

If you are in need of API keys or credentialing information for the continued development of this project, check out the shared Google Drive for more information, or reach out to me.

| Name       | Email                             | Phone Number      |
|------------|-----------------------------------|-------------------|
| Alex Boyko | alexboyko2026\@u.northwestern.edu | +1 (339)-226-1621 |

## To Do List

-   [ ] Configure Node.js and package structure for Netlify backend
-   [ ] Combine game report testing into workable prototype
-   [ ] Update player level scouting reports

## Repository Structure

#### Website Files

As of this current moment, the various HTML/CSS/JS files used in the scaffolding of the website have not been fully organized into their planned file structure. Below is a list of all the important files currently being used with their names and purposes attached.

***Pages***

-   `game_selection.html`: The portal screen used to choose games for live stat analysis, for either games on the Northwestern schedule, games on the schedule of Northwestern's opponents, or any 2025-26 Women's Basketball game.

-   `z_article_template.html`: A formatting template for all future studies to be posted to the site.

-   `z_article_list.html`: The articles tab on the home page, providing a listing and clickable links for all written content.

-   `z_home_page.html`: The home page of the site — aka the index file for the actual deployment of the site.

-   `z_live_testing.html`: The live stat analysis tool.

-   `z_schedule.html`: The page showing all scheduled games and results for the 2025-26 season, with links to team scouting reports, live stats, and game reports.

-   `z_self_scouting_report.html`: A page to perform self-scouting for every player on the Northwestern roster, taking in data from InStat, ESPN, and Sportscode.

-   `z_tbd.html`: A filler page to be used in parts of the website that are not currently implemented.

-   `z_team_page.html`: A portal screen to access the self-scouting reports.

-   `z_team_report_2.html`: The scouting reports for any team in the schedule, designated with the query parameter `team`.

*Note, the `z`* is the file naming structure has no semantic meaning. This was just to filter important files to the same place in the folder so it is more easily navigable.

***Files***

-   `game_report_logic.js`: The logic necessary to parse data from the Sportscode data uploaded to the Google Drive and analyze it for game reports.

-   `get_api_data.js`: The logic necessary to pull data from both the InStat and ESPN APIs for the various reports stored on the site.

-   `opponent_schedules.json`: The scheduling information for every opponent Northwestern plays in the 2025-26 season.

-   `team_schedule.json`: The scheduling information for every game on the Northwestern schedule, used for the game selection and schedule pages.

-   `teams.json`: The roster data for every team on the Northwestern schedule, used for team scouting.

#### Practice Dashboard

This folder contains all of the R scripts used in the creation of the Shiny dashboard used to display the practice stats tagged using Sportscode. The script `app.R` is the functional dashboard in its entirety.

This also uses the `nuwbb` package created for the specific purpose of parsing that information. For more information on it, see [here](https://github.com/aboyko243/nuwbb).

At this time, the practice dashboard is currently *inactive*.

#### Miscellaneous Files

All other remaining files, at this time, can largely be ignored.
