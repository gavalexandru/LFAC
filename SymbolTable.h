#ifndef SYMBOLTABLE_H
#define SYMBOLTABLE_H

#include <iostream>
#include <vector>
#include <utility>
#include <string>
#include <map>
#include <fstream>
#include <algorithm>

using namespace std;

struct SymbolInfo {
    string name;
    string type;           // int, float, MyClass, etc.
    string category;       // "variable", "function", "class"
    string value;          
    string returnType;     // for functions
    vector<pair<string, string>> params; // {Type, Name}
    
    void* astBody = nullptr; 
};

class SymbolTable {
public:
    string scopeName;
    SymbolTable* parent;
    vector<SymbolTable*> children;
    map<string, SymbolInfo> symbols;

    static map<string, SymbolTable*> classTableMap;

    SymbolTable(string name, SymbolTable* p = nullptr) : scopeName(name), parent(p) {
        if (p != nullptr) {
            p->children.push_back(this);
        }
    }
    
    bool addVar(string name, string type, string val = "") {
        if (symbols.count(name)) return false; 
        symbols[name] = {name, type, "variable", val, "", {}, nullptr};
        return true;
    }

    string buildsignature(string name, const vector<pair<string, string>>& paramList) {
        string signature = name + "(";
        for (size_t i = 0; i < paramList.size(); ++i) {
            signature += paramList[i].first; 
            if (i < paramList.size() - 1) signature += ",";
        }
        signature += ")";
        return signature;
    }

    string buildCallSignature(string name, const vector<string>& argTypes) {
        string signature = name + "(";
        for (size_t i = 0; i < argTypes.size(); ++i) {
            signature += argTypes[i];
            if (i < argTypes.size() - 1) signature += ",";
        }
        signature += ")";
        return signature;
    }
    
    bool hasDuplicateParameters(const vector<pair<string, string>>& paramList) {
        for (size_t i = 0; i < paramList.size(); ++i) {
            for (size_t j = i + 1; j < paramList.size(); ++j) {
                if (paramList[i].second == paramList[j].second) return true;
            }
        }
        return false;
    }
    
    bool addFunc(string returnType, string name, const vector<pair<string, string>>& paramList) {
        if(hasDuplicateParameters(paramList)) return false;
        
        string sigKey = buildsignature(name, paramList);
        
        if (symbols.count(sigKey)) return false; 

        symbols[sigKey] = {name, "function_type", "function", "", returnType, paramList, nullptr};
        return true;
    }
    
    bool addClass(string name, SymbolTable* classScope) {
        if (symbols.count(name)) return false;
        symbols[name] = {name, name, "class", "", "", {}, nullptr};
        classTableMap[name] = classScope;
        return true;
    }
    
    bool classExists(string name){
        return classTableMap.find(name) != classTableMap.end();
    }
    
    SymbolInfo* lookup(string name) {
        if (symbols.count(name)) return &symbols[name];
        if (parent != nullptr) return parent->lookup(name);
        return nullptr;
    }

    SymbolInfo* lookupCurrentScope(string name) {
        if (symbols.count(name)) return &symbols[name];
        return nullptr;
    }
    
    void printTable(ofstream& fout) {
        fout << "Scope: " << scopeName << endl;
        for (auto const& [key, info] : symbols) {
            fout << "  [" << info.category << "] " << key;
            if (info.category == "variable") fout << " (Type: " << info.type << ")";
            if (info.category == "function") fout << " (Ret: " << info.returnType << ")";
            fout << endl;
        }
        fout << endl;
        for (SymbolTable* child : children) {
            child->printTable(fout);
        }
    }
};

#endif
