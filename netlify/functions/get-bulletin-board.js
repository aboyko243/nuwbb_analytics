import { google } from "googleapis";
import fs from "fs";
import path from "path";
import process from "process";

export const handler = async (event, context) => {
  try {
    // 1. Enter the ID of the NEW spreadsheet here
    const spreadsheetId = "1JLj6hRpPuQMPvF1yeku9etBv4W8L-iYOGt-pQwFmyC8";
    
    // 2. Enter the tab name (likely 'Form Responses 1' or 'Sheet1')
    const sheetName = "Form Responses 1"; 

    const credsPath = path.join(process.cwd(), "credentials.json");
    
    if (!fs.existsSync(credsPath)) {
        throw new Error(`credentials.json not found at ${credsPath}`);
    }

    const credentials = JSON.parse(fs.readFileSync(credsPath, "utf8"));

    const auth = new google.auth.GoogleAuth({
      credentials,
      scopes: ["https://www.googleapis.com/auth/spreadsheets.readonly"],
    });

    const sheets = google.sheets({ version: "v4", auth });

    // Fetch columns A through E (Timestamp, Name, Team, Category, Note)
    // We grab 'A:E' to ensure we get all rows
    const result = await sheets.spreadsheets.values.get({
      spreadsheetId,
      range: `${sheetName}!A:E`,
    });

    return {
      statusCode: 200,
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify(result.data.values || []),
    };
  } catch (error) {
    console.error("Function Error:", error.message);
    return {
      statusCode: 500,
      body: JSON.stringify({ error: error.message }),
    };
  }
};