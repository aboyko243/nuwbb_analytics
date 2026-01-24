async function calculateGameReport(rawSheetData) {

    const headers = rawSheetData[0];
    const dataRows = rawSheetData.slice(1);

    const rawData = dataRows.map(row => {
        let obj = {};
        headers.forEach((header, index) => {
            // Use empty string for missing values to match CSV behavior
            obj[header] = row[index] !== undefined ? row[index] : "";
        });
        return obj;
    });

    const boxScoreMapping = [
        { source: "Assist", target: ["AST"], multipliers: [1] },
        { source: "DREB", target: ["REB", "DREB"], multipliers: [1, 1] },
        { source: "OREB", target: ["REB", "OREB"], multipliers: [1, 1] },
        { source: "Steal", target: ["STL"], multipliers: [1] },
        { source: "Block", target: ["BLK"], multipliers: [1] },
        { source: "Turnover", target: ["TO"], multipliers: [1] },
        { source: "Foul", target: ["PF"], multipliers: [1] },
        { source: "Foul Drawn", target: ["FD"], multipliers: [1] }
    ];
    
    const shootingMapping = [
        { source: "+2", target: ["PTS", "FGM", "FGA"], multipliers: [2, 1, 1] },
        { source: "-2", target: ["FGA"], multipliers: [1] },
        { source: "+3", target: ["PTS", "FGM", "3PM", "3PA", "FGA"], multipliers: [3, 1, 1, 1, 1] },
        { source: "-3", target: ["3PA", "FGA"], multipliers: [1, 1] },
        { source: "+FT", target: ["PTS", "FTM", "FTA"], multipliers: [1, 1, 1] },
        { source: "-FT", target: ["FTA"], multipliers: [1] }
    ];
    
    const defensiveMapping = [
        { source: "opp +2", target: ["PTS", "FGM", "FGA"], multipliers: [2, 1, 1] },
        { source: "opp -2", target: ["FGA"], multipliers: [1] },
        { source: "opp +3", target: ["PTS", "FGM", "3PM", "3PA", "FGA"], multipliers: [3, 1, 1, 1, 1] },
        { source: "opp -3", target: ["3PA", "FGA"], multipliers: [1, 1] },
        { source: "opp +FT", target: ["PTS", "FTM", "FTA"], multipliers: [1, 1, 1] },
        { source: "opp -FT", target: ["FTA"], multipliers: [1] },
        { source: "opp Turnover", target: ["TO"], multipliers: [1] }
    ];
    
     // 2. Pre-mutate: Clean Lineups
     const gameData = rawData.map(d => {
        const onCourt = d['On Court'] || "";
        const sortedLineup = [...new Set(onCourt.split(/,\s*/))].sort().join(", ");
        return {
            ...d,
            'On Court': sortedLineup,
            'LINEUP': sortedLineup.replace(/#[0-9]{1,2}\s/g, "")
        };
    });

    const playerCols = Object.keys(gameData[0]).filter(k => k.startsWith("#") && !k.endsWith("2") && !k.endsWith("3"));

    // 3. Helper to get stats (Box Score & Shooting)
    function calculateStats(type) {
        let filtered = (type === "box_score") 
            ? gameData.filter(d => d.Row === "Offense" || d.Row === "Defense")
            : gameData.filter(d => d.Row === "Shot");

        let mapping = (type === "box_score") ? boxScoreMapping : shootingMapping;

        return playerCols.map(pCol => {
            let stats = { NAME: pCol.replace(/#[0-9]{1,2}\s/g, "") };
            filtered.forEach(row => {
                const action = row[pCol];
                if (!action) return;
                action.split(", ").forEach(a => {
                    const m = mapping.find(item => item.source === a);
                    if (m) {
                        if (Array.isArray(m.target)) {
                            m.target.forEach((t, i) => stats[t] = (stats[t] || 0) + m.multipliers[i]);
                        } else {
                            stats[m.target] = (stats[m.target] || 0) + m.multiplier;
                        }
                    }
                });
            });
            return stats;
        });
    }

    const boxScorePart = calculateStats("box_score");
    const shootingPart = calculateStats("shooting");

    // 4. Merge and Finalize Box Score
    // --- Final Box Score Assembly (Your Updated Block) ---
    const finalBoxScore = boxScorePart.map(player => {
        const shoot = shootingPart.find(s => s.NAME === player.NAME) || {};
        const combined = { 
            AST: 0, OREB: 0, DREB: 0, REB: 0, STL: 0, BLK: 0, TO: 0, PF: 0, FD: 0,
            PTS: 0, FGM: 0, FGA: 0, "3PM": 0, "3PA": 0, FTM: 0, FTA: 0,
            ...player, ...shoot 
        };

        combined.GS = combined.PTS + (0.4 * combined.FGM) - (0.7 * combined.FGA) - (0.4 * (combined.FTA - combined.FTM)) + (0.7 * combined.OREB) + (0.3 * combined.DREB) + combined.STL + (0.7 * combined.AST) + (0.7 * combined.BLK) - (0.4 * combined.PF) - combined.TO;
        
        // Formatting display strings
        combined.FG = `${combined.FGM}-${combined.FGA}`;
        combined['3PT'] = `${combined['3PM']}-${combined['3PA']}`;
        combined.FT = `${combined.FTM}-${combined.FTA}`;
        
        return combined;
    }).sort((a, b) => b.PTS - a.PTS);

    // 5. Plus/Minus Calculation
    const plusMinusByLineup = d3.rollups(
        gameData.filter(d => d.Row === "First Play" || d.Row === "Defense"),
        v => {
            const pointsScored = d3.sum(v, d => {
                let pts = 0;
                if (d.Stats?.includes("+2")) pts += 2;
                if (d.Stats?.includes("+3")) pts += 3;
                if (d.Row === "First Play" && d['Play FT']) pts += (d['Play FT'].match(/\+/g) || []).length;
                return pts;
            });
            const pointsAllowed = d3.sum(v, d => {
                let pts = 0;
                if (d.Action?.includes("+2") || d['Action 2']?.includes("+2")) pts += 2;
                if (d.Action?.includes("+3") || d['Action 2']?.includes("+3")) pts += 3;
                if (d.Row === "Defense" && d['Play FT']) pts += (d['Play FT'].match(/\+/g) || []).length;
                return pts;
            });
            return pointsScored - pointsAllowed;
        },
        d => d.LINEUP
    ).map(([lineup, val]) => ({ LINEUP: lineup, plusMinus: val }));

    // 6. Duo Calculation
    const duoMap = new Map();
    plusMinusByLineup.forEach(row => {
        const players = row.LINEUP.split(", ").sort();
        for (let i = 0; i < players.length; i++) {
            for (let j = i + 1; j < players.length; j++) {
                const pairKey = `${players[i]} & ${players[j]}`;
                duoMap.set(pairKey, (duoMap.get(pairKey) || 0) + row.plusMinus);
            }
        }
    });
    const duosArray = Array.from(duoMap, ([pair, pm]) => ({ Pair: pair, plusMinus: pm })).sort((a, b) => b.plusMinus - a.plusMinus);

    const efficiencyMapping = [
        { source: "+2", target: ["PTS", "FGM", "FGA"], multipliers: [2, 1, 1] },
        { source: "-2", target: ["FGA"], multipliers: [1] },
        { source: "+3", target: ["PTS", "FGM", "3PM", "3PA", "FGA"], multipliers: [3, 1, 1, 1, 1] },
        { source: "-3", target: ["3PA", "FGA"], multipliers: [1, 1] },
        { source: "+1 FT", target: ["PTS", "FTM", "FTA"], multipliers: [1, 1, 1] },
        { source: "-1 FT", target: ["FTA"], multipliers: [1] },
        { source: "Assist", target: ["AST"], multipliers: [1] },
        { source: "Turnover", target: ["TO"], multipliers: [1] },
        { source: "Foul Drawn", target: ["FD"], multipliers: [1] }
    ];

    function getEfficiency(dataRows) {
        const stats = { PTS: 0, FGM: 0, FGA: 0, "3PM": 0, "3PA": 0, FTM: 0, FTA: 0, AST: 0, TO: 0, FD: 0 };
        
        dataRows.forEach(row => {
            // Combine Stats and Play FT into one string of events
            const events = `${row.Stats || ""}, ${row['Play FT'] || ""}`.split(/,\s*/);
            
            events.forEach(event => {
                const m = efficiencyMapping.find(item => item.source === event);
                if (m) {
                    m.target.forEach((t, i) => {
                        stats[t] = (stats[t] || 0) + m.multipliers[i];
                    });
                }
            });
        });
        return stats;
    }

    const excludedPlays = [null, undefined, '', 'No Play', 'Press Break', 'Lynx', 'Comet', 'Comet Out', 'Comet Down', 'Triangle', 'Triangle Slam', 'Mystic In', 'Atlanta', 'BOX (EOG)', 'Box Open'];

    // Filter for First Play rows and expand comma-separated Play Calls
    const playDataExpanded = gameData
        .filter(d => d.Row === "First Play")
        .flatMap(d => {
            const calls = (d['Play Call'] || "").split(/,\s*/);
            return calls.map(c => ({ ...d, 'Play Call': c }));
        });
    
    const playCalls = [...new Set(playDataExpanded.map(d => d['Play Call']))]
        .filter(p => !excludedPlays.includes(p));

    const playExecutions = [...new Set(playDataExpanded.map(d => d['Play Execution']))];

    let playStats = [];

    playCalls.forEach(play => {
        let playGroup = [];
        
        playExecutions.forEach(exec => {
            const filtered = playDataExpanded.filter(d => d['Play Call'] === play && d['Play Execution'] === exec);
            if (filtered.length === 0) return;

            const efficiency = getEfficiency(filtered);
            playGroup.push({
                PLAY: play,
                'Play Execution': exec,
                POSS: filtered.length,
                ...efficiency
            });
        });

        // Add "Overall" row for this play (equivalent to your summarize by PLAY)
        const overallPoss = d3.sum(playGroup, d => d.POSS);
        const overallStats = {
            PLAY: play,
            'Play Execution': "Overall",
            POSS: overallPoss,
            PTS: d3.sum(playGroup, d => d.PTS),
            FGM: d3.sum(playGroup, d => d.FGM),
            FGA: d3.sum(playGroup, d => d.FGA),
            "3PM": d3.sum(playGroup, d => d["3PM"]), // Fixed
            "3PA": d3.sum(playGroup, d => d["3PA"]), // Fixed
            AST: d3.sum(playGroup, d => d.AST),
            TO: d3.sum(playGroup, d => d.TO)
        };
        
        playStats.push(...playGroup, overallStats);
    });

    // Final mutation for percentages and formatting
    const finalPlayStats = playStats.map(d => ({
        ...d,
        PPP: d.POSS > 0 ? (d.PTS / d.POSS).toFixed(2) : "0.00",
        FG: `${d.FGM}-${d.FGA}`,
        "FG%": d.FGA > 0 ? ((d.FGM / d.FGA) * 100).toFixed(1) + "%" : "0%",
        "3PT": `${d["3PM"]}-${d["3PA"]}`, // Fixed
        "3P%": d["3PA"] > 0 ? ((d["3PM"] / d["3PA"]) * 100).toFixed(1) + "%" : "0%", // Fixed
        "3PR": d.FGA > 0 ? ((d["3PA"] / d.FGA) * 100).toFixed(1) + "%" : "0%", // Fixed
        "AST%": d.FGM > 0 ? ((d.AST / d.FGM) * 100).toFixed(1) + "%" : "0%",
        "TO%": d.POSS > 0 ? ((d.TO / d.POSS) * 100).toFixed(1) + "%" : "0%"
    })).sort((a, b) => b.POSS - a.POSS);

    // --- PLAY DETAILS (SHOT BREAKDOWN) ---

    const shotAttributes = ["Shot Location", "Shot Type", "Shot Quality", "Shot Clock"];

    // Filter for First Play rows with a shot result (+ or -)
    const shotRows = gameData.filter(d => 
        d.Row === "First Play" && (d.Stats?.includes("+") || d.Stats?.includes("-"))
    );

    // Pivot Longer equivalent
    let playDetailsRaw = [];
    shotRows.forEach(d => {
        const make = d.Stats.includes("+") ? 1 : 0;
        const calls = (d['Play Call'] || "").split(/,\s*/);
        
        calls.forEach(call => {
            shotAttributes.forEach(attr => {
                playDetailsRaw.push({
                    PLAY: call,
                    'Play Execution': d['Play Execution'] || "Unknown",
                    Variable: attr,
                    Level: d[attr] || "N/A",
                    Make: make
                });
            });
        });
    });

    function getGroupedDetails(data, groupKeys) {
        return d3.rollups(
            data,
            v => ({
                Attempts: v.length,
                Makes: d3.sum(v, d => d.Make),
                "FG%": ((d3.sum(v, d => d.Make) / v.length) * 100).toFixed(1) + "%"
            }),
            ...groupKeys.map(key => (d => d[key]))
        ).flatMap(function transform(d) {
            // This recursively flattens the d3.rollup Map into a flat array of objects
            const recurse = (map, keys, obj = {}) => {
                if (keys.length === 0) return [{ ...obj, ...map }];
                return Array.from(map, ([key, value]) => 
                    recurse(value, keys.slice(1), { ...obj, [keys[0]]: key })
                ).flat();
            };
            return recurse(d[1], groupKeys.slice(1), { [groupKeys[0]]: d[0] });
        });
    }

    const byExecution = getGroupedDetails(playDetailsRaw, ["PLAY", "Play Execution", "Variable", "Level"]);
    const overall = getGroupedDetails(playDetailsRaw, ["PLAY", "Variable", "Level"])
        .map(d => ({ ...d, "Play Execution": "Overall" }));

    const finalPlayDetails = [...byExecution, ...overall]
        .sort((a, b) => b.Attempts - a.Attempts);

    // --- BLOB / SLOB STATS ---

    const blobSlobCalls = [...new Set(
        gameData.filter(d => (d.Row === "BLOB O" || d.Row === "SLOB O") && d['Play Call'])
        .map(d => d['Play Call'])
    )];

    const blobSlobStats = blobSlobCalls.map(play => {
        const filtered = gameData.filter(d => (d.Row === "BLOB O" || d.Row === "SLOB O") && d['Play Call'] === play);
        const efficiency = getEfficiency(filtered);
        const poss = filtered.length;

        return {
            PLAY: play,
            POSS: poss,
            PTS: efficiency.PTS,
            PPP: poss > 0 ? (efficiency.PTS / poss).toFixed(2) : "0.00",
            FG: `${efficiency.FGM}-${efficiency.FGA}`,
            "FG%": efficiency.FGA > 0 ? ((efficiency.FGM / efficiency.FGA) * 100).toFixed(1) + "%" : "0%",
            "3PT": `${efficiency["3PM"] || 0}-${efficiency["3PA"] || 0}`,
            "3P%": efficiency["3PA"] > 0 ? ((efficiency["3PM"] / efficiency["3PA"]) * 100).toFixed(1) + "%" : "0%",
            "3PR": efficiency.FGA > 0 ? ((efficiency["3PA"] / efficiency.FGA) * 100).toFixed(1) + "%" : "0%",
            "AST%": efficiency.FGM > 0 ? ((efficiency.AST / efficiency.FGM) * 100).toFixed(1) + "%" : "0%",
            "TO%": poss > 0 ? ((efficiency.TO / poss) * 100).toFixed(1) + "%" : "0%",
            FD: efficiency.FD
        };
    }).sort((a, b) => b.POSS - a.POSS);

     // --- SHOT CATEGORY EFFICIENCY ---
     const shotCategoryResults = {};
     const shotCategories = [
         { label: "Shot Type", key: "Shot Type", values: ["Layup", "Post Move", "Floater/Runner", "Jump Shot"] },
         { label: "Shot Clock", key: "Shot Clock", values: ["0-5 sec", "6-10 sec", "11-21 sec", "22-30 sec"] }
     ];
 
     shotCategories.forEach(cat => {
         shotCategoryResults[cat.label] = cat.values.map(val => {
             const filtered = gameData.filter(d => d.Row === "Shot" && d[cat.key] === val);
             const efficiency = getEfficiency(filtered);
             const shots = filtered.length;
             return {
                 [cat.label]: val,
                 SHOTS: shots,
                 PTS: efficiency.PTS,
                 PPS: shots > 0 ? (efficiency.PTS / shots).toFixed(2) : "0.00",
                 FG: `${efficiency.FGM}-${efficiency.FGA}`,
                 "FG%": efficiency.FGA > 0 ? ((efficiency.FGM / efficiency.FGA) * 100).toFixed(1) + "%" : "0%"
             };
         });
     });
    // --- DEFENSIVE STATS LOGIC ---

    // Specialized defensive efficiency helper
    function getDefensiveEfficiency(dataRows) {
        const stats = { PTS: 0, FGM: 0, FGA: 0, "3PM": 0, "3PA": 0, FTM: 0, FTA: 0, TO: 0 };
        
        dataRows.forEach(row => {
            // Combine Action and Action 2 into one string of events
            const events = `${row.Action || ""}, ${row['Action 2'] || ""}`.split(/,\s*/);
            
            events.forEach(event => {
                const m = defensiveMapping.find(item => item.source === event);
                if (m) {
                    m.target.forEach((t, i) => {
                        stats[t] = (stats[t] || 0) + m.multipliers[i];
                    });
                }
            });
        });
        return stats;
    }

    // 1. Scheme Stats
    const defenseExpanded = gameData
        .filter(d => d.Row === "Defense")
        .flatMap(d => {
            const schemes = (d['Defensive Scheme'] || "").split(/,\s*/);
            return schemes.filter(s => s !== "").map(s => ({ ...d, 'Defensive Scheme': s }));
        });

    const uniqueSchemes = [...new Set(defenseExpanded.map(d => d['Defensive Scheme']))];

    const schemeStats = uniqueSchemes.map(scheme => {
        const filtered = defenseExpanded.filter(d => d['Defensive Scheme'] === scheme);
        const eff = getDefensiveEfficiency(filtered);
        const poss = filtered.length;

        return {
            SCHEME: scheme,
            POSSESSIONS: poss,
            "POINTS ALLOWED": eff.PTS,
            PPP: poss > 0 ? (eff.PTS / poss).toFixed(2) : "0.00",
            "TOs FORCED": eff.TO,
            "TO RATE": poss > 0 ? ((eff.TO / poss) * 100).toFixed(1) + "%" : "0%",
            FG: `${eff.FGM}-${eff.FGA}`,
            "FG%": eff.FGA > 0 ? ((eff.FGM / eff.FGA) * 100).toFixed(1) + "%" : "0%",
            "3PT": `${eff["3PM"] || 0}-${eff["3PA"] || 0}`,
            "3P%": eff["3PA"] > 0 ? ((eff["3PM"] / eff["3PA"]) * 100).toFixed(1) + "%" : "0%"
        };
    }).sort((a, b) => b.POSSESSIONS - a.POSSESSIONS);

    // 2. Defensive Shot Info (Shot Breakdown by Scheme)
    const shotKeys = Object.keys(gameData[0]).filter(k => 
        k.startsWith("Shot Clock") || k.startsWith("Shot Quality") || k.startsWith("Shot Type")
    );

    let defensiveShotRaw = [];
    defenseExpanded.forEach(d => {
        shotKeys.forEach(key => {
            if (d[key]) {
                defensiveShotRaw.push({
                    'Defensive Scheme': d['Defensive Scheme'],
                    Variable: key.replace(/\s*\d+$/, ""), // Remove trailing digits (e.g., "Shot Type 2" -> "Shot Type")
                    Level: d[key]
                });
            }
        });
    });

    // Group and Count (Using the manual flattening approach since d3.flatRollups was erroring)
    const defensiveShotInfo = d3.rollups(
        defensiveShotRaw,
        v => v.length,
        d => d['Defensive Scheme'],
        d => d.Variable,
        d => d.Level
    ).flatMap(([scheme, vars]) => 
        Array.from(vars, ([variable, levels]) => 
            Array.from(levels, ([level, count]) => ({
                "Defensive Scheme": scheme,
                Variable: variable,
                Level: level,
                Value: count
            }))
        ).flat()
    );

    // --- TEXAS LINEUP STATS ---
    const texasLineups = [...new Set(
        gameData.filter(d => d['Defensive Scheme']?.includes("Texas"))
        .map(d => d['On Court'])
    )];

    const texasLineupStats = texasLineups.map(lineup => {
        const filtered = gameData.filter(d => d.Row === "Defense" && d['On Court'] === lineup);
        const eff = getDefensiveEfficiency(filtered);
        const poss = filtered.length;

        return {
            LINEUP: lineup.replace(/#[0-9]{1,2}\s/g, ""),
            POSS: poss,
            PTS: eff.PTS,
            PPP: poss > 0 ? (eff.PTS / poss).toFixed(2) : "0.00",
            "TOs FORCED": eff.TO,
            "TO RATE": poss > 0 ? ((eff.TO / poss) * 100).toFixed(1) + "%" : "0%",
            FG: `${eff.FGM}-${eff.FGA}`,
            "FG%": eff.FGA > 0 ? ((eff.FGM / eff.FGA) * 100).toFixed(1) + "%" : "0%",
            "3PT": `${eff["3PM"] || 0}-${eff["3PA"] || 0}`,
            "3P%": eff["3PA"] > 0 ? ((eff["3PM"] / eff["3PA"]) * 100).toFixed(1) + "%" : "0%"
        };
    }).filter(d => d.POSS > 0).sort((a, b) => b.POSS - a.POSS);

    // --- PLAYER USAGE ---

    // Get total possessions per player (Denominator)
    const playerPossCount = {};
    gameData.filter(d => d.Row === "First Play").forEach(d => {
        const lineup = (d.LINEUP || "").split(/,\s*/);
        lineup.forEach(name => {
            playerPossCount[name] = (playerPossCount[name] || 0) + 1;
        });
    });

    const playerUsage = finalBoxScore.map(p => {
        const possOnCourt = playerPossCount[p.NAME] || 0;
        // Use || 0 to catch undefined/null values
        const fga = p.FGA || 0;
        const fd = p.FD || 0;
        const to = p.TO || 0;

        const usg = possOnCourt > 0 ? ((fga + fd + to) / possOnCourt * 100).toFixed(1) : 0;
        
        return {
            NAME: p.NAME,
            FGA: fga,
            FD: fd,
            TO: to,
            POSS_ON: possOnCourt,
            "USG%": usg + "%"
        };
    }).sort((a, b) => parseFloat(b["USG%"]) - parseFloat(a["USG%"]));

    // --- PLAY BY PLAY LOG ---

    const validRegex = /\+2|-2|\+3|-3|Foul Drawn|Turnover/;

    const playLog = gameData.filter(d => d.Row === "First Play").map(d => {
        // Reduce Stats column based on regex
        const cleanStats = (d.Stats || "").split(/,\s*/)
            .filter(s => validRegex.test(s))
            .join(", ");

        // Identify which player performed the action
        let activePlayer = playerCols.filter(col => {
            const val = d[col] || "";
            return val.split(/,\s*/).some(s => validRegex.test(s));
        }).map(col => col.replace(/#[0-9]{1,2}\s/g, "")).join(", ");

        // FT Counting
        const ftCount = (d['Play FT']?.match(/\+/g) || []).length;

        return {
            POSS: d['Instance number'],
            "Play Call": d['Play Call'] || "No Play",
            Player: activePlayer || "N/A",
            Result: cleanStats || "N/A",
            "Play FT": ftCount > 0 ? ftCount : "",
            "Shot Clock": d['Shot Clock'],
            "Shot Location": d['Shot Location'],
            "Shot Quality": d['Shot Quality'],
            "Shot Type": d['Shot Type'],
            "Play Execution": d['Play Execution'],
            Quarter: d.Quarter
        };
    });

    return {
        boxScore: finalBoxScore,
        plusMinus: plusMinusByLineup,
        duos: duosArray,
        playStats: finalPlayStats,
        playDetails: finalPlayDetails,
        blobSlob: blobSlobStats,
        shotTypeStats: shotCategoryResults["Shot Type"],
        shotClockStats: shotCategoryResults["Shot Clock"],
        schemeStats: schemeStats,
        defensiveShot: defensiveShotInfo,
        texasLineups: texasLineupStats,
        playerUsage: playerUsage,
        playLog: playLog
    };
}