/// <reference types="node" />
import { readFileSync, writeFileSync } from "fs";

import { dereference } from "@readme/openapi-parser";

type TableCell = boolean | number | string | undefined;

function codeBlock(code: string, type = "txt") {
  let block = "```";
  block += `${type}\n`;
  block += `${code}\n`;
  block += "```\n\n";

  return block;
}

function normalizeTableCell(cell: TableCell) {
  return String(cell ?? "")
    .replace(/\s+/g, " ")
    .trim()
    .replaceAll("|", "\\|");
}

function tableHeader(headers: string[]) {
  const header = headers.join(" | ");
  const divider = headers.map(() => "---").join(" | ");

  return `| ${header} |\n| ${divider} |\n`;
}

function tableRow(row: TableCell[]) {
  return `| ${row.map(normalizeTableCell).join(" | ")} |\n`;
}

function markdownTableRow(row: TableCell[]) {
  let html = "<tr>\n";
  html += row.map((cell) => `<td>${cell ?? ""}</td>`).join("\n");
  html += "\n</tr>\n";

  return html;
}

function collapsedSection(title: string, content: string) {
  return `<details><summary>${title}</summary>\n\n${content.trimEnd()}\n\n</details>`;
}

function getParameters(parameters: any[]) {
  return parameters.flatMap((parameter) => {
    return parameter.schema
      ? Object.entries(parameter.schema.properties as Record<string, any>).map(([name, props]) => {
          return {
            description: props.description,
            in: parameter.in,
            name,
            required: parameter.schema.required?.includes(name) ?? false,
            type: props.type
          };
        })
      : [parameter];
  });
}

interface Operation {
  description?: string;
  parameters?: any[];
  requestBody?: any;
  responses: Record<string, any>;
  summary: string;
  tags: string[];
}

const apiMethods = ["get", "post", "put", "delete", "patch"];
const docsFile = "tmp/api_swagger_doc.json";
const api = (await dereference(JSON.parse(readFileSync(docsFile, "utf-8")))) as {
  paths: Record<string, Record<string, Operation>>;
};

const v2Paths = Object.entries(api.paths).reduce<Record<string, Record<string, Record<string, Operation>>>>(
  (acc, [path, entry]) => {
    if (!path.includes("/v2/")) return acc;

    const [method] = Object.keys(entry);
    const [tag] = entry[method].tags;

    if (!acc[tag]) acc[tag] = {};
    acc[tag][path] = entry;

    return acc;
  },
  {}
);

const apiDocMarkdown = Object.entries(v2Paths)
  .reduce((acc, [type, paths]) => {
    const header = type
      .split("_")
      .map((word) => word[0].toUpperCase() + word.slice(1))
      .join(" ");

    const result = [...acc, `## ${header}\n\n`];

    Object.entries(paths as object)
      .sort()
      .forEach(([path, entry]) => {
        Object.entries(entry as object)
          .sort(([methodA], [methodB]) => apiMethods.indexOf(methodA) - apiMethods.indexOf(methodB))
          .forEach(([method, operation]) => {
            result.push(`### ${operation.summary}\n\n`);
            result.push(`${operation.description?.trim() ?? ""}\n\n`);
            result.push(codeBlock(`${method.toUpperCase()} ${path}`));

            if (operation?.parameters?.length > 0) {
              result.push(tableHeader(["Attribute", "In", "Type", "Required", "Description"]));
              getParameters(operation.parameters).forEach((parameter) => {
                result.push(
                  tableRow([parameter.name, parameter.in, parameter.type, parameter.required, parameter.description])
                );
              });
              result.push("\n");
            }

            result.push("#### Responses\n\n");
            Object.entries(operation.responses as Record<string, any>).forEach(([code, response]) => {
              result.push("<table>\n");
              result.push(markdownTableRow(["Code", "Description"]));
              const description = response.examples
                ? collapsedSection(response.description, codeBlock(JSON.stringify(response.examples, null, 2), "json"))
                : response.description;
              result.push(markdownTableRow([code, description]));
              result.push("</table>\n");
            });
            result.push("\n");
          });
      });

    return result;
  }, [] as string[])
  .join("");

export function apiDocs() {
  writeFileSync("docs/api/v2-endpoints.md", `${apiDocMarkdown.trimEnd()}\n`);

  return {
    link: "/api/reference.html"
  };
}
