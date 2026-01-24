# packages ----
library(tidyverse)

# data ----
game_data <- read_csv("25-26 Game CSV Master - 2025.12.18 Loyola.csv")

game_data <- game_data %>%
  mutate(`On Court` = map_chr(str_split(`On Court`, ",\\s*"), ~ paste(sort(unique(.x)), collapse = ", ")),
         LINEUP = gsub("#[0-9]{1,2} ", "", `On Court`))
# box score ----

## general info ----
clean_data <- function(df, player_name) {
  df %>%
    count(!!sym(player_name)) %>%
    separate_rows(!!sym(player_name), sep = ", ") %>%
    group_by(!!sym(player_name)) %>%
    summarise(value = sum(n), .groups = "drop") %>%
    filter(!is.na(!!sym(player_name)))
}

reformat_data <- function(df, player_name, mapping) {
  df %>%
    left_join(mapping, by = join_by(!!sym(player_name) == "source")) %>%
    mutate(contribution = value * multiplier) %>%
    group_by(target) %>%
    summarise(total = sum(contribution), .groups = "drop") %>%
    filter(!is.na(target)) %>%
    pivot_wider(names_from = target, values_from = total) %>%
    mutate(NAME = player_name, .before = 1)
}

aggregate_data <- function(box_score, df) {
  bind_rows(box_score, df) %>%
    mutate(across(-NAME, ~replace_na(.x, 0)))
}

players <- grep("#", names(game_data), value = TRUE)
players <- players[!str_detect(players, "2$")]

## for shooting box score ----
box_score_template <- tibble(
  NAME = character(),
  AST = numeric(),
  OREB = numeric(),
  DREB = numeric(),
  REB = numeric(),
  STL = numeric(),
  BLK = numeric(),
  TO = numeric(),
  PF = numeric(),
  FD = numeric())

box_score_mapping <- tribble(
  ~source, ~target, ~multiplier,
  "Assist", "AST", 1,
  "DREB", "REB", 1,
  "DREB", "DREB", 1,
  "OREB", "REB", 1,
  "OREB", "OREB", 1,
  "Steal", "STL", 1,
  "Block", "BLK", 1,
  "Turnover", "TO", 1,
  "Foul", "PF", 1,
  "Foul Drawn", "FD", 1)

## for non-shooting box score ----
shooting_stats_template <- tibble(
  NAME = character(),
  PTS = numeric(),
  FGM = numeric(),
  FGA = numeric(),
  `3PM` = numeric(),
  `3PA` = numeric(),
  FTM = numeric(),
  FTA = numeric())

shooting_stats_mapping <- tribble(
  ~source, ~target, ~multiplier,
  "+2", "PTS", 2,
  "+2", "FGM", 1,
  "+2", "FGA", 1,
  "-2", "FGA", 1,
  "+3", "PTS", 3,
  "+3", "FGM", 1,
  "+3", "3PM", 1,
  "+3", "3PA", 1,
  "+3", "FGA", 1,
  "-3", "3PA", 1,
  "-3", "FGA", 1,
  "+FT", "PTS", 1,
  "+FT", "FTM", 1,
  "+FT", "FTA", 1,
  "-FT", "FTA", 1)

## define function ----
get_box_score <- function(df, type) {
  
  # Identify players ----
  players <- grep("#", names(df), value = TRUE)

  # Initialize box score ----
  if (type == "box_score") {
    box_score <- box_score_template
    mapping <- box_score_mapping
    df <- df %>%
      filter(Row %in% c("Offense", "Defense"))
    
  } else if (type == "shooting") {
    box_score <- shooting_stats_template
    mapping <- shooting_stats_mapping
    df <- df %>%
      filter(Row == "Shot")
    
  } else {
    stop("Invalid `type` specified. Must be 'box_score' or 'shooting'")
  }
  
  # Build results ----
  for (player_name in players) {
    box_score <- df %>%
      clean_data(player_name = player_name) %>%
      reformat_data(player_name = player_name, mapping = mapping) %>%
      aggregate_data(box_score = box_score) %>%
      mutate(NAME = sub("#[0-9]{1,2} ", "", NAME))
  }
  
  box_score
  
}

## combine dfs ----
box_score <- get_box_score(game_data, type = "box_score") %>%
  full_join(get_box_score(game_data, type = "shooting"), by = join_by(NAME == NAME))

box_score[is.na(box_score)] <- 0

box_score <- box_score %>%
  mutate(`Game Score` = PTS + 0.4 * FGM - 0.7 * FGA - 0.4*(FTA - FTM) + 0.7 * OREB + 0.3 * DREB + STL + 0.7 * AST + 0.7 * BLK - 0.4 * PF - TO)

display <- box_score %>%
  mutate(FG = paste0(FGM, "-", FGA), `3PT` = paste0(`3PM`, "-", `3PA`), FT = paste0(FTM, "-", FTA)) %>%
  arrange(desc(PTS)) %>%
  select(NAME, PTS, FG, `3PT`, FT, REB, OREB, DREB, BLK, STL, TO, PF)

# plus minus ----
plus_minus <- game_data %>%
  filter(Row %in% c("First Play", "Defense")) %>%
  mutate(made_fts = if_else(is.na(str_count(`Play FT`, "\\+")), 0, str_count(`Play FT`, "\\+")),
         points_scored = case_when(str_detect(Stats, "\\+2") ~ 2,
                                   str_detect(Stats, "\\+3") ~ 3, .default = 0),
         points_scored = if_else(Row == "First Play", points_scored + made_fts, points_scored),
         points_allowed = case_when(str_detect(Action, "\\+2") ~ 2,
                                    str_detect(`Action 2`, "\\+2") ~ 2,
                                    str_detect(Action, "\\+3") ~ 3,
                                    str_detect(`Action 2`, "\\+3") ~ 3,, .default = 0),
         points_allowed = if_else(Row == "Defense", points_allowed + made_fts, points_allowed)) %>%
  summarize(`Plus Minus` = sum(points_scored) - sum(points_allowed), .by = LINEUP)

# need consistent ft logic for plus/minus, this will not be accurate
# at least one row should have lineups + fts
# double check logic with sean, doesn't match instat or espn

individual_plus_minus <- plus_minus %>%
  mutate(NAME = strsplit(LINEUP, ",\\s*")) %>%
  unnest(NAME) %>%
  summarise(`Plus Minus` = sum(`Plus Minus`), .by = NAME)

duos <- plus_minus %>%
  mutate(players = strsplit(LINEUP, ",\\s*"),
         pairs = map(players, ~ {g <- expand.grid(player_1 = .x, player_2 = .x, stringsAsFactors = FALSE)
               g[g$player_1 != g$player_2, ]})) %>%
  unnest(pairs) %>%
  summarize(`Plus Minus` = sum(`Plus Minus`), .by = c(player_1, player_2))

# shot locations ----
player_shot_locations <- game_data %>%
  filter(Row == "Shot") %>%
  select(all_of(players), `Shot Location`) %>%
  pivot_longer(cols = -'Shot Location', names_to = "player", values_to = "value") %>%
  mutate(value = as.numeric(str_extract_all(value, "-?\\d*\\.?\\d+"))) %>%
  filter(!is.na(value), !is.na(`Shot Location`)) %>%
  mutate(made = value > 0, attempt_value = if_else(value > 0, value, 0)) %>%
  group_by(player, `Shot Location`) %>%
  summarise(makes = sum(made, na.rm = TRUE), attempts = n(),
            percent = round(makes / attempts * 100, digits = 2),
            ppp = round(sum(attempt_value) / attempts, digits = 2), .groups = "drop") %>%
  mutate(label = paste0(makes, "/", attempts, " (", percent, "%)"),
         player = sub("#[0-9]{1,2} ", "", player))

team_shot_locations <- player_shot_locations %>%
  mutate(points = ppp * attempts) %>%
  summarize(makes = sum(makes, na.rm = TRUE), attempts = sum(attempts, na.rm = TRUE),
            percent = round(makes / attempts * 100, digits = 2), ppp = round(sum(points) / attempts, digits = 2),
            label = paste0(makes, "/", attempts, " (", percent, "%)"), .by = `Shot Location`)

# efficiency ----
clean_events <- function(df, col) {
  df %>%
    count(!!sym(col)) %>%
    separate_rows(!!sym(col), sep = ", ") %>%
    group_by(!!sym(col)) %>%
    summarise(value = sum(n), .groups = "drop") %>%
    filter(!is.na(!!sym(col)))
}

reformat_events <- function(df, mapping, label = "TEAM") {
  df %>%
    left_join(mapping, by = join_by(Stats == "source")) %>%
    mutate(contribution = value * multiplier) %>%
    group_by(target) %>%
    summarise(total = sum(contribution), .groups = "drop") %>%
    filter(!is.na(target)) %>%
    pivot_wider(names_from = target, values_from = total) %>%
    mutate(NAME = label, .before = 1)
}

efficiency_mapping <- tribble(
  ~source, ~target, ~multiplier,
  "+2", "PTS", 2,
  "+2", "FGM", 1,
  "+2", "FGA", 1,
  "-2", "FGA", 1,
  "+3", "PTS", 3,
  "+3", "FGM", 1,
  "+3", "3PM", 1,
  "+3", "3PA", 1,
  "+3", "FGA", 1,
  "-3", "3PA", 1,
  "-3", "FGA", 1,
  "+1 FT", "PTS", 1,
  "+1 FT", "FTM", 1,
  "+1 FT", "FTA", 1,
  "-1 FT", "FTA", 1,
  "Assist", "AST", 1,
  "Turnover", "TO", 1,
  "Foul Drawn", "FD", 1)

efficiency_template <- tibble(
  NAME = character(),
  PTS = numeric(),
  FGM = numeric(),
  FGA = numeric(),
  `3PM` = numeric(),
  `3PA` = numeric(),
  FTM = numeric(),
  FTA = numeric(),
  AST = numeric(),
  TO = numeric(),
  FD = numeric())

get_efficiency <- function(df) {
  
  df <- df %>%
    mutate(
      Events = paste(Stats, `Play FT`, sep = ", ")
    )
  
  efficiency_template %>%
    aggregate_data(
      clean_events(df, "Events") %>%
        rename(Stats = Events) %>%
        reformat_events(mapping = efficiency_mapping)
    )
}

# play efficiency ----
## counting stats ----
play_calls <- unique(game_data$`Play Call`)
excluded_plays <- c(NA, 'No Play', 'Press Break', 'Lynx', 'Comet', 'Comet Out', 'Comet Down', 'Triangle', 'Triangle Slam', 'Mystic In', 'Atlanta', 'BOX (EOG)', 'Box Open')
play_calls <- setdiff(play_calls, excluded_plays)

play_stats <- tibble()

# play_stats <- play_stats %>%
#   group_by(PLAY) %>%
#   summarize(
#     POSS = first(POSS),
#     PTS = sum(PTS),
#     PPP = round(sum(PTS) / POSS, digits = 2),
#     FG = paste0(sum(FGM), "-", sum(FGA)),
#     `FG%` = if_else(FGA == 0, "0%", paste0(round(sum(FGM) / sum(FGA) * 100, digits = 1), "%")),
#     `3PT` = paste0(sum(`3PM`), "-", sum(`3PA`)),
#     `3P%` = if_else(`3PA` == 0, "0%", paste0(round(sum(`3PM`) / sum(`3PA`) * 100, digits = 1), "%")),
#     `3PR` = if_else(FGA == 0, "0%", paste0(round(sum(`3PA`) / sum(FGA) * 100, digits = 1), "%")),
#     `AST%` = if_else(FGM == 0, "0%", paste0(round(sum(AST) / sum(FGM) * 100, digits = 1), "%")),
#     `TO%` = paste0(round(sum(TO) / sum(POSS) * 100, digits = 1), "%"),
#     FD = sum(FD)) %>%
#   arrange(desc(POSS))

execution <- unique(game_data$`Play Execution`)

for (play in play_calls) {
  for (e in execution) {
    n_possessions <- game_data %>%
      separate_rows(`Play Call`, sep = ",\\s*") %>%
      filter(Row == "First Play", `Play Call` == play, `Play Execution` == e) %>%
      nrow()
    
    stats <- game_data %>%
      separate_rows(`Play Call`, sep = ",\\s*") %>%
      filter(Row == "First Play", `Play Call` == play,`Play Execution` == e) %>%
      get_efficiency() %>%
      mutate(PLAY = play, POSS = n_possessions, `Play Execution` = e)
    
    play_stats <- play_stats %>% rbind(stats)
  }
}

play_stats <- play_stats %>%
  select(-c(NAME)) %>%
  bind_rows(play_stats %>%
              summarize(across(where(is.numeric), sum, na.rm = TRUE), .by = PLAY) %>%
              mutate(`Play Execution` = "Overall")) %>%
  mutate(PPP = round(PTS / POSS, digits = 2),
         FG = paste0(FGM, "-", FGA),
         `FG%` = if_else(FGA == 0, "0%", paste0(round(FGM / FGA * 100, digits = 1), "%")),
         `3PT` = paste0(`3PM`, "-", `3PA`),
         `3P%` = if_else(`3PA` == 0, "0%", paste0(round(`3PM` / `3PA` * 100, digits = 1), "%")),
         `3PR` = if_else(FGA == 0, "0%", paste0(round(`3PA` / FGA * 100, digits = 1), "%")),
         `AST%` = if_else(FGM == 0, "0%", paste0(round(AST / FGM * 100, digits = 1), "%")),
         `TO%` = paste0(round(TO / POSS * 100, digits = 1), "%")) %>%
  arrange(desc(POSS)) %>%
  select(PLAY, `Play Execution`, POSS, PTS, PPP, FG, `FG%`, `3PT`, `3P%`, `3PR`, `AST%`, `TO%`)

## play details ----
game_data %>%
  separate_rows(`Play Call`, sep = ",\\s*") %>%
  filter(Row == 'First Play') %>%
  mutate(Make = case_when(str_detect(Stats, "\\+") ~ "1",
                          str_detect(Stats, "\\-") ~ "0", .default = NA)) %>%
  select(`Play Call`, `Play Execution`, `Shot Location`, `Shot Type`, `Shot Quality`, `Shot Clock`, Make) %>%
  pivot_longer(
    cols = -c(`Play Call`, `Play Execution`),
    names_to = "Variable",
    values_to = "Level"
  ) %>%
  filter(!is.na(Level)) %>%
  group_by(`Play Call`, `Play Execution`, Variable, Level) %>%
  summarize(Value = n(), .groups = "drop") %>% view()

play_details <- game_data %>%
  separate_rows(`Play Call`, sep = ",\\s*") %>%
  mutate(Make = case_when(str_detect(Stats, "\\+") ~ 1,
                          str_detect(Stats, "\\-") ~ 0, .default = NA)) %>%
  filter(Row == 'First Play', !is.na(Make)) %>%
  select(`Play Call`, `Play Execution`, `Shot Location`, `Shot Type`, `Shot Quality`, `Shot Clock`, Make) %>%
  pivot_longer(
    cols = c(`Shot Location`, `Shot Type`, `Shot Quality`, `Shot Clock`),
    names_to = "Variable",
    values_to = "Level")

by_execution <- play_details %>%
  summarize(Attempts = n(),
            Makes = sum(Make), .by = c(`Play Call`, `Play Execution`, Variable, Level))

overall <- play_details %>%
  summarize(Makes = sum(Make), Attempts = n(), .by = c(`Play Call`, Variable, Level)) %>%
  mutate(`Play Execution` = "Overall")

play_details <- bind_rows(by_execution, overall)

# blob slob ----
blob_slob_calls <- game_data %>%
  filter(Row %in% c("BLOB O", "SLOB O"), !is.na(`Play Call`)) %>%
  count(`Play Call`) %>% pull(`Play Call`)

blob_slob_stats <- tibble()

for (play in blob_slob_calls) {
  n_possessions <- game_data %>%
    filter(Row %in% c("BLOB O", "SLOB O"), `Play Call` == play) %>%
    nrow()
  
  stats <- game_data %>%
    filter(Row %in% c("BLOB O", "SLOB O"), `Play Call` == play) %>%
    get_efficiency() %>%
    mutate(PLAY = play, POSS = n_possessions)
  
  blob_slob_stats <- blob_slob_stats %>% rbind(stats)
  
}

blob_slob_stats <- blob_slob_stats %>%
  group_by(PLAY) %>%
  summarize(
    POSS = first(POSS),
    PTS = sum(PTS),
    PPP = round(sum(PTS) / POSS, digits = 2),
    FG = paste0(sum(FGM), "-", sum(FGA)),
    `FG%` = if_else(FGA == 0, "0%", paste0(round(sum(FGM) / sum(FGA) * 100, digits = 1), "%")),
    `3PT` = paste0(sum(`3PM`), "-", sum(`3PA`)),
    `3P%` = if_else(`3PA` == 0, "0%", paste0(round(sum(`3PM`) / sum(`3PA`) * 100, digits = 1), "%")),
    `3PR` = if_else(FGA == 0, "0%", paste0(round(sum(`3PA`) / sum(FGA) * 100, digits = 1), "%")),
    `AST%` = if_else(FGM == 0, "0%", paste0(round(sum(AST) / sum(FGM) * 100, digits = 1), "%")),
    `TO%` = paste0(round(sum(TO) / sum(POSS) * 100, digits = 1), "%"),
    FD = sum(FD)) %>%
  arrange(desc(POSS))

# shot efficiencies ----
types <- c("Layup", "Post Move", "Floater/Runner", "Jump Shot")
times <- c("0-5 sec", "6-10 sec", "11-21 sec", "22-30 sec")

type_stats <- tibble()
time_stats <- tibble()

for (type in types) {
  n_possessions <- game_data %>%
    filter(Row == "Shot", `Shot Type` == type) %>%
    nrow()
  
  stats <- game_data %>%
    filter(Row == "Shot", `Shot Type` == type) %>%
    get_efficiency() %>%
    mutate(`SHOT TYPE` = type, SHOTS = n_possessions)
  
  type_stats <- type_stats %>% rbind(stats)
  
}

type_stats <- type_stats %>%
  mutate(PPS = round(PTS / SHOTS, digits = 2),
    FG = paste0(FGM, "-", FGA),
    `FG%` = paste0(round(FGM / FGA * 100, digits = 1), "%"),
    `3PT` = paste0(`3PM`, "-", `3PA`),
    `3P%` = round(`3PM` / `3PA` * 100, digits = 1),
    `3P%` = if_else(is.na(`3P%`), "0%", paste0(`3P%`, "%"))) %>%
  select(`SHOT TYPE`, SHOTS, PTS, PPS, FG, `FG%`, `3PT`, `3P%`) %>%
  arrange(desc(SHOTS))

for (time in times) {
  n_possessions <- game_data %>%
    filter(Row == "Shot", `Shot Clock` == time) %>%
    nrow()
  
  stats <- game_data %>%
    filter(Row == "Shot", `Shot Clock` == time) %>%
    get_efficiency() %>%
    mutate(`SHOT CLOCK` = time, SHOTS = n_possessions)
  
  time_stats <- time_stats %>% rbind(stats)
  
}

time_stats <- time_stats %>%
  mutate(PPS = round(PTS / SHOTS, digits = 2),
         FG = paste0(FGM, "-", FGA),
         `FG%` = paste0(round(FGM / FGA * 100, digits = 1), "%"),
         `3PT` = paste0(`3PM`, "-", `3PA`),
         `3P%` = round(`3PM` / `3PA` * 100, digits = 1),
         `3P%` = if_else(is.na(`3P%`), "0%", paste0(`3P%`, "%"))) %>%
  select(`SHOT CLOCK`, SHOTS, PTS, PPS, FG, `FG%`, `3PT`, `3P%`) %>%
  arrange(desc(SHOTS))

# defensive scheme analysis ----
## define function ----
defensive_mapping <- tribble(
  ~source, ~target, ~multiplier,
  "opp +2", "PTS", 2,
  "opp +2", "FGM", 1,
  "opp +2", "FGA", 1,
  "opp -2", "FGA", 1,
  "opp +3", "PTS", 3,
  "opp +3", "FGM", 1,
  "opp +3", "3PM", 1,
  "opp +3", "3PA", 1,
  "opp +3", "FGA", 1,
  "opp -3", "3PA", 1,
  "opp -3", "FGA", 1,
  "opp +FT", "PTS", 1,
  "opp +FT", "FTM", 1,
  "opp +FT", "FTA", 1,
  "opp -FT", "FTA", 1,
  "opp Turnover", "TO", 1)

defensive_template <- tibble(
  NAME = character(),
  PTS = numeric(),
  FGM = numeric(),
  FGA = numeric(),
  `3PM` = numeric(),
  `3PA` = numeric(),
  FTM = numeric(),
  FTA = numeric(),
  TO = numeric())

reformat_defensive_events <- function(df, mapping, label = "OPP") {
  df %>%
    left_join(mapping, by = join_by(Action == "source")) %>%
    mutate(contribution = value * multiplier) %>%
    group_by(target) %>%
    summarise(total = sum(contribution), .groups = "drop") %>%
    filter(!is.na(target)) %>%
    pivot_wider(names_from = target, values_from = total) %>%
    mutate(NAME = label, .before = 1)
}

get_defensive_efficiency <- function(df) {
  
  df <- df %>%
    mutate(
      Action = paste(Action, `Action 2`, sep = ", ")
    )
  
  defensive_template %>%
    aggregate_data(
      clean_events(df, "Action") %>%
        reformat_defensive_events(mapping = defensive_mapping)
    )
}

## apply to schemes ----
schemes <- unique(game_data$`Defensive Scheme`)

scheme_stats <- tibble()

for (scheme in schemes) {
  n_possessions <- game_data %>%
    separate_rows(`Defensive Scheme`, sep = ",\\s*") %>%
    filter(Row == "Defense", `Defensive Scheme` == scheme) %>%
    nrow()
  
  stats <- game_data %>%
    separate_rows(`Defensive Scheme`, sep = ",\\s*") %>%
    filter(Row == "Defense", `Defensive Scheme` == scheme) %>%
    get_defensive_efficiency() %>%
    mutate(SCHEME = scheme, POSS = n_possessions)
  
  scheme_stats <- scheme_stats %>% rbind(stats)
  
}

scheme_stats <- scheme_stats %>%
  mutate(PPP = round(PTS / POSS, digits = 2),
    `TO RATE` = paste0(round(TO / POSS * 100, digits = 1), "%"),
    FG = paste0(FGM, "-", FGA),
    `FG%` = if_else(FGA == 0, "0%", paste0(round(FGM / FGA * 100, digits = 1), "%")),
    `3PT` = paste0(`3PM`, "-", `3PA`),
    `3P%` = if_else(`3PA` == 0, "0%", paste0(round(`3PM` / `3PA` * 100, digits = 1), "%"))) %>%
    rename(POSSESSIONS = POSS, `POINTS ALLOWED` = PTS, `TOs FORCED` = TO) %>%
  select(SCHEME, POSSESSIONS, `POINTS ALLOWED`, PPP, `TOs FORCED`, `TO RATE`, FG, `FG%`, `3PT`, `3P%`) %>%
  arrange(desc(POSSESSIONS))

defensive_shot_info <- game_data %>%
  separate_rows(`Defensive Scheme`, sep = ",\\s*") %>%
  filter(Row == "Defense", !is.na(`Defensive Scheme`)) %>%
  select(`Defensive Scheme`, starts_with("Shot Clock"), starts_with("Shot Quality"), starts_with("Shot Type")) %>%
  pivot_longer(
    cols = -`Defensive Scheme`,
    names_to = "Variable",
    values_to = "Level"
  ) %>%
  filter(!is.na(Level)) %>%
  mutate(Variable = str_remove(Variable, "\\s*\\d+$")) %>%
  group_by(`Defensive Scheme`, Variable, Level) %>%
  summarise(Value = n(), .groups = "drop")

# primary defender ----
player_cols <- grep("#", names(game_data), value = TRUE)

primary_defender_stats <- tibble()

for (player in player_cols) {
  n_possessions <- game_data %>%
    filter(Row == "Opponent Shot", str_detect(!!sym(player), "Primary Defender")) %>%
    nrow()
  
  stats <- game_data %>%
    filter(Row == "Opponent Shot", str_detect(!!sym(player), "Primary Defender")) %>%
    get_defensive_efficiency() %>%
    mutate(NAME = player, POSS = n_possessions)
  
  primary_defender_stats <- primary_defender_stats %>% rbind(stats)
  
}

primary_defender_stats <- primary_defender_stats %>%
  mutate(NAME = NAME %>%
           str_remove("^#\\d{1,2}\\s+") %>%
           str_remove("\\s\\d$")) %>%
  aggregate(. ~ NAME, sum, na.rm = TRUE) %>%
  mutate(PPP = round(PTS / POSS, digits = 2),
         FG = paste0(FGM, "-", FGA),
         `FG%` = paste0(round(FGM / FGA * 100, digits = 1), "%"),
         `3PT` = paste0(`3PM`, "-", `3PA`),
         `3P%` = if_else(`3PA` == 0, "0%", paste0(round(`3PM` / `3PA` * 100, digits = 1), "%"))) %>% 
  select(NAME, POSS, PTS, PPP, FG, `FG%`, `3PT`, `3P%`) %>% 
  arrange(desc(POSS))

# texas lineups ----
texas_lineups <- game_data %>%
  filter(str_detect(`Defensive Scheme`, "Texas")) %>%
  count(`On Court`) %>% pull(`On Court`)

texas_lineup_stats <- tibble()

for (lineup in texas_lineups) {
  n_possessions <- game_data %>%
    filter(Row == "Defense", `On Court` == lineup) %>%
    nrow()
  
  stats <- game_data %>%
    filter(Row == "Defense", `On Court` == lineup) %>%
    get_defensive_efficiency() %>%
    mutate(LINEUP = lineup, POSS = n_possessions)
  
  texas_lineup_stats <- texas_lineup_stats %>% rbind(stats)
  
}

texas_lineup_stats <- texas_lineup_stats %>%
  mutate(
    LINEUP = gsub("#[0-9]{1,2} ", "", LINEUP),
    PPP = round(PTS / POSS, digits = 2),
    `TOs FORCED` = TO,
    `TO RATE` = round(TO / POSS * 100, digits = 1),
    FG = paste0(FGM, "-", FGA),
    `FG%` = round(FGM / FGA * 100, digits = 1),
    `3PT` = paste0(`3PM`, "-", `3PA`),
    `3P%` = if_else(`3PA` == 0, "0%", paste0(round(`3PM` / `3PA` * 100, digits = 1), "%"))) %>% 
  select(LINEUP, POSS, PTS, PPP, `TOs FORCED`, `TO RATE`, FG, `FG%`, `3PT`, `3P%`) %>%
  arrange(desc(POSS))

# player usage ----
player_usage <- box_score %>%
  select(NAME, FGA, FD, TO) %>%
  left_join(game_data %>%
              filter(Row == "First Play") %>%
              separate_rows(LINEUP, sep = ",\\s*") %>%
              count(LINEUP, name = "n"), by = join_by(NAME == LINEUP)) %>%
  mutate(USG = (FGA + FD + TO) / n * 100)

# play by play log ----
valid_results <- c("\\+2", "-2", "\\+3", "-3", "Foul Drawn", "Turnover")
valid_regex <- paste(valid_results, collapse = "|")

reduce_stats <- function(x) {
  x %>%
    str_split(",\\s*") %>%
    map_chr(~ paste(str_subset(.x, valid_regex), collapse = ", "))
}

play_log <- game_data %>%
  filter(Row == "First Play") %>%
  mutate(
    Stats = reduce_stats(Stats),
    across(all_of(players), reduce_stats)) %>%
  rowwise() %>%
  mutate(
    Player = paste(
      players[ c_across(all_of(players)) != "" ],
      collapse = ", "
    )
  ) %>%
  ungroup() %>%
  mutate(`Play Call` = if_else(is.na(`Play Call`), "No Play", `Play Call`),
         Player = gsub("#[0-9]{1,2} ", "", Player),
         Player = if_else(Player == "", "N/A", Player),
         Stats = if_else(Stats == "", "N/A", Stats),
         `Play FT` = if_else(str_count(`Play FT`, "\\+") > 0, str_count(`Play FT`, "\\+"), NA)) %>%
  rename(POSS = `Instance number`, Result = Stats) %>%
  select(POSS, `Play Call`, Player, Result, `Play FT`, `Shot Clock`, `Shot Location`, `Shot Quality`,
         `Shot Type`, `Play Execution`, Quarter)

