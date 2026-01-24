# load packages ----
library(tidyverse)
library(shiny)
library(bslib)
library(ggthemes)
library(gt)
library(gtExtras)
library(DT)
library(sf)
library(glue)
library(nuwbb)

practice_data <- read_csv("practice_dashboard/practice_data.csv")

box_score <- get_box_score(df = practice_data, type = "box_score")

location_data <- get_shot_locations(df = practice_data) %>%
  mutate(player = sub("#[0-9]{1,2} ", "", player))

location_data %>%
  filter(player == "Xamiya Walton") %>%
  make_shot_plot()
  
play_efficiency <- get_play_efficiency(df = practice_data)

play_efficiency %>%
  gt() %>%
  data_color(
    columns = vars(PPP, `AST %`, `3PR`),
    colors = scales::col_numeric(palette = c("darkred", "white", "darkgreen"), domain = NULL))
