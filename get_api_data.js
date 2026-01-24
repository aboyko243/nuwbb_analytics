/**
 * Global helper to fetch the team config and both API datasets
 */
async function getTeamData(teamKey) {
    try {
        // 1. Get the IDs from your local JSON
        const teamsResponse = await fetch('./teams.json');
        const teamsData = await teamsResponse.json();
        const teamConfig = teamsData[teamKey];

        if (!teamConfig) throw new Error(`Team "${teamKey}" not found in config.`);

        // 2. Fire off both API requests simultaneously
        const [espnData, instatData, schedule] = await Promise.all([
            fetchESPN(teamConfig.espnId),
            fetchInStat(teamConfig.instatId),
            fetchSchedule(teamConfig.espnId)
        ]);

        // 2. Identify the most recent finished game ID
        const lastGame = [...schedule.events].reverse().find(e => 
            e.competitions.some(comp => comp.boxscoreAvailable === true)
        );
        
        let boxscore = null;
        if (lastGame) {
            boxscore = await fetchGameBoxscore(lastGame.id);
        } else {
            console.warn("No games with an available boxscore were found.");
        }

        return {
            config: teamConfig,
            espn: espnData,
            instat: instatData,
            schedule: schedule,
            boxscore: boxscore
        };
    } catch (err) {
        console.error("Library Error:", err);
        throw err;
    }
}

async function getPlayerData(teamKey, playerKey) {
    try {
        // 1. Get the configuration from teams.json
        const teamsResponse = await fetch('./teams.json');
        const teamsData = await teamsResponse.json();
        
        // Find the team object
        const teamConfig = teamsData[teamKey];
        if (!teamConfig) throw new Error(`Team "${teamKey}" not found.`);

        // Find the specific player in the athletes array
        const playerConfig = teamConfig.athletes.find(a => a.espnId === playerKey);
        if (!playerConfig) throw new Error(`Player ID "${playerKey}" not found in ${teamKey}.`);

        // 2. Fire off API requests using specific IDs
        // Use teamConfig.espnId for team-wide stats
        // Use playerConfig.espnId (which is the playerKey) for gamelog
        // Use playerConfig.instatId for InStat data
        const [espnTeamData, playerGamelog] = await Promise.all([
            fetchESPN(teamConfig.espnId),
            fetchPlayerGamelog(playerConfig.espnId),
        ]);

        return {
            player: playerConfig,
            team: teamConfig,
            espn: espnTeamData,
            gamelog: playerGamelog
        };
    } catch (err) {
        console.error("Library Error:", err);
        throw err;
    }
}

async function fetchESPN(espnId) {
    const url = `https://site.api.espn.com/apis/site/v2/sports/basketball/womens-college-basketball/teams/${espnId}/athletes/statistics?season=2026`;
    const res = await fetch(url);
    return res.json();
}

async function fetchPlayerGamelog(espnId) {
    const url = `https://site.web.api.espn.com/apis/common/v3/sports/basketball/womens-college-basketball/athletes/${espnId}/gamelog?season=2026`;
    const res = await fetch(url);
    return res.json();
}

async function fetchSchedule(espnId) {
    const url = `https://site.api.espn.com/apis/site/v2/sports/basketball/womens-college-basketball/teams/${espnId}/schedule?season=2026`;
    const res = await fetch(url);
    return res.json();
}

async function fetchGameBoxscore(gameId) {
    const url = `https://site.api.espn.com/apis/site/v2/sports/basketball/womens-college-basketball/summary?event=${gameId}`;
    const res = await fetch(url);
    return res.json();
}

async function fetchInStat(instatId, tpl = "318") {
    const url = `/.netlify/functions/instat?team_id=${instatId}&tpl=${tpl}`;
    const res = await fetch(url);
    if (!res.ok) throw new Error(`InStat Function Error: ${res.status}`);
    return res.json();
}