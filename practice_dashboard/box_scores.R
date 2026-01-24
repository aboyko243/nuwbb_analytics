# load packages ----
library(tidyverse)
library(nuwbb)

# load data ----
practice_data <- read_csv("practice_dashboard/practice_data.csv")

box_score <- get_box_score(df = practice_data, type = "box_score") %>%
  filter(NAME != "Other")

# output table ----
datatable(box_score, rownames = FALSE,
          options = list(
            pageLength = 12,
            columnDefs = list(list(width = '66px', targets = "_all")),
            dom = 'Brtip',
            paging = FALSE,
            info = FALSE,
            buttons = c('copy', 'csv', 'excel', 'pdf', 'print')),
          extensions = "Buttons",
          class = 'stripe hover cell-border compact') %>%
  formatStyle(
    columns = names(box_score),
    `font-size` = '14px',
    padding = '5px')

# 3pt leaderboard ----
leaderboard <- box_score %>%
  mutate(`3P%` = round(`3PM` / `3PA` * 100, digits = 2),
         `3P%` = if_else(is.na(`3P%`), 0, `3P%`),
         `3Pr` = round(`3PA` / FGA * 100, digits = 2)) %>%
  select(NAME, `3PM`, `3PA`, `3P%`, `3Pr`)
