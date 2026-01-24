// netlify/functions/instat.js
const fetch = (...args) => import('node-fetch').then(({default: fetch}) => fetch(...args));

exports.handler = async (event) => {
  // 1. Match these to exactly what is in your .env file
  const ID = process.env.ID; 
  const KEY = process.env.KEY;

  if (!ID || !KEY) {
    return { statusCode: 500, body: JSON.stringify({ error: "Missing API Credentials in .env" }) };
  }

  // 2. Get parameters (Updated default tpl to 318 as requested)
  const { tpl = "318", team_id = "2537", match_id, season_id = "36" } = event.queryStringParameters;

  const baseUrl = "https://service.instatfootball.com/feed.php";
  const params = new URLSearchParams({
    id: ID,
    key: KEY,
    tpl: tpl,
    format: "json",
    team_id: team_id,
    season_id: season_id,
    lang: "en"
  });
  
  if (match_id) params.append("match_id", match_id);

  try {
    console.log(`Fetching InStat data for Team: ${team_id}, TPL: ${tpl}...`);
    const response = await fetch(`${baseUrl}?${params.toString()}`);
    
    if (!response.ok) throw new Error(`InStat API Error: ${response.status}`);
    
    const data = await response.json();

    return {
      statusCode: 200,
      headers: { 
        "Content-Type": "application/json",
        "Access-Control-Allow-Origin": "*" // Allows local testing
      },
      body: JSON.stringify(data),
    };
  } catch (error) {
    console.error("InStat Function Error:", error.message);
    return {
      statusCode: 500,
      body: JSON.stringify({ error: error.message }),
    };
  }
};