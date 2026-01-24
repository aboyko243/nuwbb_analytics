import { google } from "googleapis";
import fs from "fs";
import path from "path";
import process from "process";

export const handler = async (event, context) => {
  try {
    const sheetName = event.queryStringParameters.sheet || "2025.12.18 Loyola";

    // process.cwd() points to the root of your project folder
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
    const spreadsheetId = "1IdNnJfy9QXoSlck7GzXe3nklJnGSFrDLXlSINooVBeA";

    const result = await sheets.spreadsheets.values.get({
      spreadsheetId,
      range: `${sheetName}!A1:AU1000`,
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