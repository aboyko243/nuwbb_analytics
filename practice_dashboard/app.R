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

# player_data <- read_csv("player_data.csv") %>%
#   mutate(headshot_url = paste0("https://a.espncdn.com/combiner/i?img=/i/headshots/womens-college-basketball/players/full/", player_id, ".png"))

# Load data ----
practice_data <- read_csv("practice_data.csv")

# Get cumulative stats ----
box_score <- get_box_score(df = practice_data, type = "box_score") %>%
  filter(NAME != "Other")

# 3PT Leaderboard ----
leaderboard <- box_score %>%
  mutate(`3P%` = round(`3PM` / `3PA` * 100, digits = 2),
         `3P%` = if_else(is.na(`3P%`), 0, `3P%`),
         `3Pr` = round(`3PA` / FGA * 100, digits = 2)) %>%
  select(NAME, `3PM`, `3PA`, `3P%`, `3Pr`)

# Shot location data ----
location_data <- get_shot_locations(df = practice_data) %>%
  mutate(player = sub("#[0-9]{1,2} ", "", player))

# Getting touch stats ----
touch_stats <- get_touch_stats(df = practice_data)

# Play Efficiency ----
play_efficiency <- get_play_efficiency(df = practice_data)

# Hustle Stats ----
hustle_stats <- get_box_score(df = practice_data, type = "hustle") %>%
  filter(NAME != "Other")

# ui ---- 
ui <- page_navbar(
  title = tagList(icon("basketball", class = "me-2"), "Practice Dashboard"),
  theme = bs_theme(version = 5, bootswatch = "lux", primary = "#4E2A84"),
  tags$head(tags$link(rel = "shortcut icon", href = "https://nusports.com/images/logos/site/site.png")),
  tags$style(HTML(".custom-card {--bs-card-spacer-y: 0em; padding-top: 10px;}
                  .sidebar {height: 97.7%;}
                  
                  .navbar.navbar-default {
                    background-color: #4E2A84 !important;
                    border-color: #4E2A84 !important;
                  }
                  .navbar.navbar-default .navbar-brand,
                  .navbar.navbar-default .navbar-nav > li > a {
                    color: #ffffff !important;
                  }
                  .navbar.navbar-default .navbar-nav > li > a:hover {
                    color: #FFD460 !important;}")),


  nav_panel(title = "Practice Box Scores", icon = icon(name = "magnifying-glass", lib = "font-awesome"),
            card(full_screen = TRUE, DTOutput("main_table", height = "100%"), height = "650px")),
  
  nav_panel(title = "3PT Leaderboard", icon = icon(name = "bullseye", lib = "font-awesome"),

            
            
            fluidRow(
              column(
                width = 6,
                card(h4("3PT Leaderboard"),
                  DTOutput(outputId = "leaderboard"), height = "650px"
                )
              ),
              
              column(
                width = 6,
                card(height = "650px",
                     h4("Individual Shot Charts"),
                     fluidRow(
                    selectInput(
                    inputId = "Option1",
                    label = "Select a Player:",
                    choices = box_score$NAME,
                    selectize = TRUE)),
                  
                  plotOutput("shot_chart")
                )
              )
            )

  ),
  
  nav_panel(title = "Touch Stats", icon = icon(name = "hand", lib = "font-awesome"),
            card(full_screen = TRUE, 
                 
                 fluidRow(
                 
                 selectInput(
                   inputId = "Option2",
                   label = "Select a Player:",
                   choices = box_score$NAME,
                   selectize = TRUE),
                 
                 selectInput(
                   inputId = "Option3",
                   label = "Change Metrics:",
                   choices = c("Time per Touch", "Time on Ball", "Number of Touches"),
                   selectize = TRUE)),
                 
                 plotOutput("touch_stats", height = "100%"), height = "650px")),
  
  nav_panel(title = "Play Efficiency", icon = icon(name = "clipboard", lib = "font-awesome"),
            card(gt_output("play_efficiency"), height = "650px")),
  
  nav_panel(title = "Hustle Stats", icon = icon(name = "bolt", lib = "font-awesome"),
            card(h4("Hustle Stats"), DTOutput("hustle_stats"), height = "650px"))
  
)

# server ----
server <- function(input, output, session) {
  
  output$main_table <- renderDT({
    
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
    
  })
  
  output$leaderboard <- renderDT({
    req(input$Option1)
    
    datatable(leaderboard, rownames = FALSE,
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
        columns = names(leaderboard),
        `font-size` = '16px',
        padding = '5px',
        'NAME',
        backgroundColor = styleEqual(
          input$Option1,
          "#FFF3CD"
        ),
        fontWeight = styleEqual(
          input$Option1,
          "bold"
        )
      )
    
  })
  
  # output$headshot <- render_gt({
  #   player_data %>%
  #     filter(player == input$Option2) %>%
  #     mutate(info = str_c(position, " •  #", jersey)) %>%
  #     select(headshot_url, player, info) %>%
  #     gt() %>%
  #     text_transform(
  #       locations = cells_body(columns = headshot_url),
  #       fn = function(x) {
  #         glue(
  #           '<div style="position: relative; width: 220px; height: 160px;">
  #          <img src="{player_data$logo[which(player_data$headshot_url == x)]}" 
  #               style="position: absolute; width: 220px; height: 160px; opacity: 0.2;">
  #          <img src="{player_data$headshot_url[which(player_data$headshot_url == x)]}" 
  #               style="position: absolute; width: 220px; height: 160px;">
  #        </div>'
  #         )}) %>%
  #     cols_merge(columns = c(player, info), pattern = "{1}<br>{2}") %>%
  #     cols_label(player = "", headshot_url = "") %>%
  #     tab_style(style = list(cell_text(size = px(18), weight = "bold", align = "center")),
  #               locations = cells_body(columns = player)) %>%
  #     cols_width(headshot_url ~ px(260), player ~ px(150))
  # })
  
  output$shot_chart <- renderPlot({
    
    location_data %>%
      filter(player == input$Option1) %>%
      make_shot_plot()

  })
  
  output$touch_stats <- renderPlot({
    
    touch_stats %>%
      filter(Row == input$Option2) %>%
      ggplot(aes(x = practice, y = !!sym(input$Option3), label = !!sym(input$Option3))) +
      geom_col(fill = "#4E2A84") +
      geom_line() +
      geom_label() +
      theme_minimal() +
      labs(x = "Practice Number")
    
  })
  
  output$play_efficiency <- render_gt({
    
    play_efficiency %>%
      arrange(desc(PPP)) %>%
      gt() %>%
      data_color(
        columns = vars(PPP, `FG%`, `3P%`, `AST %`, `3PR`),
        colors = scales::col_numeric(palette = c("darkred", "white", "darkgreen"), domain = NULL))
    
  })
  
  output$hustle_stats <- renderDT({
    
    datatable(hustle_stats, rownames = FALSE,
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
        columns = names(hustle_stats),
        `font-size` = '14px',
        padding = '5px')
    
  })

}

# run the app ----
shinyApp(ui = ui, server = server)
