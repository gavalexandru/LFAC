%{
#include <stdio.h>
#include "limbaj.tab.h"
#include <string>
%}
%option noyywrap
%%
"int"|"float"|"string"|"bool" {yylval.str_val = strdup(yytext); return TYPE;}
"true" {yylval.boolval = true;return TRUE;}
"false" {yylval.boolval = false;return FALSE;}
"class" {yylval.str_val = strdup(yytext);return CLASS;}
"new" {yylval.str_val = strdup(yytext);return NEW;}
"Print" {yylval.str_val = strdup(yytext);return PRINT;}
"=" {yylval.str_val = strdup(yytext); return ASSIGN;}
"&&" {yylval.str_val = strdup(yytext);return AND;}
"||" {yylval.str_val = strdup(yytext);return OR;}
"!" {yylval.str_val = strdup(yytext);return NOT;}
"!=" {yylval.str_val = strdup(yytext);return NOT_EQUAL;}
"==" {yylval.str_val = strdup(yytext);return EQUAL;}
"<" {yylval.str_val = strdup(yytext);return LESS;}
">" {yylval.str_val = strdup(yytext);return GREATER;}
"<=" {yylval.str_val = strdup(yytext);return LESS_EQUAL;}
">=" {yylval.str_val = strdup(yytext);return GREATER_EQUAL;}
"if" {yylval.str_val = strdup(yytext);return IF;}
"else" {yylval.str_val = strdup(yytext);return ELSE;}
"for" {yylval.str_val = strdup(yytext);return FOR;}
"while" {yylval.str_val = strdup(yytext);return WHILE;}
"start" {return BGIN;}
"return" {yylval.str_val = strdup(yytext);return RETURN;}
"end" {return END;}
[a-zA-Z][a-zA-Z0-9]* {yylval.str_val = strdup(yytext); return ID;}
-?[0-9]+ { yylval.num = atoi(yytext); return INTEGER; }
-?[0-9]+\.[0-9]+ { yylval.floatval = atof(yytext); return FLOAT;}
[ \t\r] ;
\n {yylineno++;}
. {return yytext[0];}

 
